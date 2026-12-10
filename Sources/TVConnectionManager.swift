import Foundation
import Network
import Combine
import Darwin

enum TVKey: Int, CaseIterable {
    case num1 = 1
    case num2 = 2
    case num3 = 3
    case num4 = 4
    case num5 = 5
    case num6 = 6
    case num7 = 7
    case num8 = 8
    case num9 = 9
    case num0 = 10

    case up = 11
    case down = 12
    case left = 13
    case right = 14
    case ok = 15

    case back = 16
    case menu = 18
    case home = 19
    case power = 20

    case volUp = 21
    case volDown = 22
    case mute = 23

    case chUp = 27
    case chDown = 28
    case source = 29
    case mouseLeft = 39
    case mouseRight = 40
    case enter = 68
}

enum TVBoxPushMode: String {
    case push = "push"
    case api = "api"
    case liveApi = "liveApi"
}

struct DiscoveredTV: Identifiable, Hashable {
    var id: String { ip }
    let ip: String
    let name: String
}

final class TVConnectionManager: ObservableObject {
    @Published var tvIP: String {
        didSet {
            UserDefaults.standard.set(tvIP, forKey: "tcl_tv_ip")
        }
    }
    @Published var isConnected: Bool = false
    @Published var isConnecting: Bool = false
    @Published var tvModelName: String = "TCL 电视"
    @Published var statusToast: String? = nil
    @Published var isScanning: Bool = false
    @Published var discoveredTVs: [DiscoveredTV] = []
    @Published var searchHistory: [String] = []

    private let controlPort: UInt16 = 6553
    private let tvBoxPort: Int = 9978
    private let ioQueue = DispatchQueue(label: "com.xuhongnan.tclremote.io", qos: .userInteractive)

    private var connection: NWConnection?
    private var heartbeatTimer: DispatchSourceTimer?
    private var recvBuffer = Data()
    private var pendingPayloads: [String] = []
    private var toastWorkItem: DispatchWorkItem?

    init() {
        let savedIP = UserDefaults.standard.string(forKey: "tcl_tv_ip") ?? "192.168.1.69"
        self.tvIP = savedIP
        self.searchHistory = UserDefaults.standard.stringArray(forKey: "tvbox_search_history") ?? []
        connect()
    }

    func ensureConnected() {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            if self.connection == nil || (!self.isConnected && !self.isConnecting) {
                self.connectInternal()
            } else {
                // Probe connection liveness with a lightweight heartbeat
                self.sendRawInternal("150>>")
            }
        }
    }

    func connect(to newIP: String? = nil) {
        if let ip = newIP?.trimmingCharacters(in: .whitespacesAndNewlines), !ip.isEmpty {
            DispatchQueue.main.async {
                self.tvIP = ip
            }
            ioQueue.async { [weak self] in
                self?.connectInternal(overrideIP: ip)
            }
        } else {
            ioQueue.async { [weak self] in
                self?.connectInternal()
            }
        }
    }

    func disconnect() {
        ioQueue.async { [weak self] in
            self?.teardownInternal()
        }
    }

    // MARK: - Remote Actions

    func sendKey(_ key: TVKey) {
        sendPayload("149>>\(key.rawValue)")
    }

    func sendNumber(_ digit: Int) {
        guard (0...9).contains(digit) else { return }
        let code = (digit == 0) ? 10 : digit
        sendPayload("149>>\(code)")
    }

    func movePointer(dx: Int, dy: Int) {
        guard dx != 0 || dy != 0 else { return }
        sendPayload("151>>\(dx)>>\(dy)")
    }

    func clickPointer() {
        sendKey(.mouseLeft)
    }

    func openApp(_ packageName: String, displayName: String? = nil) {
        sendPayload("223>>OPEN>>\(packageName)")
        if let name = displayName {
            showToast("正在电视上打开 \(name)…")
        }
    }

    func openTVBox() {
        openApp("com.github.tvbox.osc.jun", displayName: "TVBox")
    }

    func sendIMEText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        sendPayload("155>>\(trimmed)")
        showToast("已发送文字到电视输入框")
    }

    // MARK: - TVBox Port 9978 Actions

    func searchTVBox(keyword: String) {
        let word = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return }

        saveSearchHistory(word)
        // Ensure TVBox is foregrounded first
        sendPayload("223>>OPEN>>com.github.tvbox.osc.jun")
        showToast("正在电视搜片：\(word)")

        postTVBoxAction(params: ["do": "search", "word": word], retryCount: 2) { [weak self] ok in
            if ok {
                Haptics.notify(.success)
                self?.showToast("已在电视搜出「\(word)」")
            } else {
                Haptics.notify(.warning)
                self?.showToast("请确认电视已打开 TVBox 后再试")
            }
        }
    }

    func pushTVBoxURL(_ urlString: String, mode: TVBoxPushMode = .push) {
        let clean = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        sendPayload("223>>OPEN>>com.github.tvbox.osc.jun")
        postTVBoxAction(params: ["do": mode.rawValue, "url": clean], retryCount: 2) { [weak self] ok in
            if ok {
                Haptics.notify(.success)
                self?.showToast("链接已推送至 TVBox")
            } else {
                Haptics.notify(.error)
                self?.showToast("推送失败，请确认 TVBox 正在运行")
            }
        }
    }

    func clearSearchHistory() {
        searchHistory = []
        UserDefaults.standard.removeObject(forKey: "tvbox_search_history")
    }

    private func saveSearchHistory(_ word: String) {
        DispatchQueue.main.async {
            var list = self.searchHistory.filter { $0 != word }
            list.insert(word, at: 0)
            if list.count > 12 {
                list = Array(list.prefix(12))
            }
            self.searchHistory = list
            UserDefaults.standard.set(list, forKey: "tvbox_search_history")
        }
    }

    private func postTVBoxAction(params: [String: String], retryCount: Int, completion: @escaping (Bool) -> Void) {
        let ip = tvIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: "http://\(ip):\(tvBoxPort)/action") else {
            completion(false)
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3.0
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")

        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=?")

        let bodyString = params.map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v
            return "\(ek)=\(ev)"
        }.joined(separator: "&")

        request.httpBody = bodyString.data(using: .utf8)

        URLSession.shared.dataTask(with: request) { [weak self] _, response, error in
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), error == nil {
                DispatchQueue.main.async { completion(true) }
            } else if retryCount > 0 {
                DispatchQueue.global().asyncAfter(deadline: .now() + 1.6) {
                    self?.postTVBoxAction(params: params, retryCount: retryCount - 1, completion: completion)
                }
            } else {
                DispatchQueue.main.async { completion(false) }
            }
        }.resume()
    }

    // MARK: - Subnet Discovery

    func scanSubnet() {
        guard !isScanning else { return }
        DispatchQueue.main.async {
            self.isScanning = true
            self.discoveredTVs = []
        }

        let prefix = detectSubnetPrefix() ?? subnetPrefix(from: tvIP) ?? "192.168.1"
        let group = DispatchGroup()
        let lock = NSLock()
        var found: [DiscoveredTV] = []

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let sem = DispatchSemaphore(value: 32)

            for host in 1...254 {
                sem.wait()
                group.enter()
                let candidateIP = "\(prefix).\(host)"
                self.probeSingleHost(ip: candidateIP) { tv in
                    if let tv = tv {
                        lock.lock()
                        found.append(tv)
                        let snapshot = found
                        lock.unlock()
                        DispatchQueue.main.async {
                            self.discoveredTVs = snapshot
                        }
                    }
                    sem.signal()
                    group.leave()
                }
            }

            group.wait()
            DispatchQueue.main.async {
                self.isScanning = false
                if let first = found.first {
                    self.connect(to: first.ip)
                    self.showToast("已自动发现并连接 \(first.name)")
                } else {
                    self.showToast("未扫描到开机的 TCL 电视")
                }
            }
        }
    }

    private func probeSingleHost(ip: String, completion: @escaping (DiscoveredTV?) -> Void) {
        let tcpOpts = NWProtocolTCP.Options()
        tcpOpts.connectionTimeout = 1
        tcpOpts.noDelay = true
        let params = NWParameters(tls: nil, tcp: tcpOpts)
        guard let port = NWEndpoint.Port(rawValue: controlPort) else {
            completion(nil)
            return
        }

        let conn = NWConnection(host: NWEndpoint.Host(ip), port: port, using: params)
        let probeQueue = DispatchQueue(label: "probe.\(ip)")
        var finished = false
        let finishLock = NSLock()

        func finish(_ result: DiscoveredTV?) {
            finishLock.lock()
            defer { finishLock.unlock() }
            guard !finished else { return }
            finished = true
            conn.cancel()
            completion(result)
        }

        probeQueue.asyncAfter(deadline: .now() + 0.9) {
            finish(nil)
        }

        conn.stateUpdateHandler = { [weak self] state in
            guard let self = self else {
                finish(nil)
                return
            }
            switch state {
            case .ready:
                let frame = self.makeFrame("159>>1>>0")
                conn.send(content: frame, completion: .contentProcessed { err in
                    if err != nil {
                        finish(nil)
                        return
                    }
                    conn.receive(minimumIncompleteLength: 4, maximumLength: 2048) { data, _, _, _ in
                        guard let data = data, data.count >= 4 else {
                            finish(DiscoveredTV(ip: ip, name: "TCL 电视 (\(ip))"))
                            return
                        }
                        let text = String(decoding: data, as: UTF8.self)
                        if text.contains("TCL") || text.contains("253>>") || text.contains("159>>") {
                            let model = self.extractModelName(from: text) ?? "TCL 电视"
                            finish(DiscoveredTV(ip: ip, name: model))
                        } else {
                            finish(nil)
                        }
                    }
                })
            case .failed, .cancelled:
                finish(nil)
            default:
                break
            }
        }
        conn.start(queue: probeQueue)
    }

    // MARK: - Core TCP 6553 Framing & Lifecycle

    private func sendPayload(_ payload: String) {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            if self.isConnected, self.connection != nil {
                self.sendRawInternal(payload)
            } else {
                if self.pendingPayloads.count < 8 {
                    self.pendingPayloads.append(payload)
                }
                self.connectInternal()
            }
        }
    }

    private func connectInternal(overrideIP: String? = nil) {
        teardownInternal()

        let ip = (overrideIP ?? tvIP).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ip.isEmpty, let port = NWEndpoint.Port(rawValue: controlPort) else { return }

        DispatchQueue.main.async {
            self.isConnecting = true
            self.isConnected = false
        }

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.connectionTimeout = 3
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 10

        let params = NWParameters(tls: nil, tcp: tcpOptions)
        let conn = NWConnection(host: NWEndpoint.Host(ip), port: port, using: params)
        self.connection = conn
        self.recvBuffer.removeAll(keepingCapacity: true)

        conn.stateUpdateHandler = { [weak self] state in
            guard let self = self, self.connection === conn else { return }
            switch state {
            case .ready:
                DispatchQueue.main.async {
                    self.isConnecting = false
                    self.isConnected = true
                }
                // Plaintext session handshake verified on TCL MS828
                self.sendRawInternal("159>>1>>0")
                self.startHeartbeat()
                self.receiveLoop(on: conn)

                let queued = self.pendingPayloads
                self.pendingPayloads.removeAll()
                for item in queued {
                    self.sendRawInternal(item)
                }

            case .failed, .cancelled:
                DispatchQueue.main.async {
                    self.isConnecting = false
                    self.isConnected = false
                }
                self.stopHeartbeat()
                if self.connection === conn {
                    self.connection = nil
                }

            case .waiting:
                DispatchQueue.main.async {
                    self.isConnecting = false
                    self.isConnected = false
                }

            default:
                break
            }
        }

        conn.start(queue: ioQueue)
    }

    private func teardownInternal() {
        stopHeartbeat()
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        recvBuffer.removeAll()
        DispatchQueue.main.async {
            self.isConnected = false
            self.isConnecting = false
        }
    }

    private func sendRawInternal(_ payload: String) {
        guard let conn = connection else { return }
        let frame = makeFrame(payload)
        conn.send(content: frame, completion: .contentProcessed { [weak self] error in
            if error != nil {
                self?.teardownInternal()
            }
        })
    }

    private func makeFrame(_ payload: String) -> Data {
        let utf8 = Array(payload.utf8)
        let len = UInt32(utf8.count)
        var data = Data(capacity: 4 + utf8.count)
        data.append(UInt8((len >> 24) & 0xFF))
        data.append(UInt8((len >> 16) & 0xFF))
        data.append(UInt8((len >> 8) & 0xFF))
        data.append(UInt8(len & 0xFF))
        data.append(contentsOf: utf8)
        return data
    }

    private func receiveLoop(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self = self, self.connection === conn else { return }
            if let data = data, !data.isEmpty {
                self.recvBuffer.append(data)
                self.processRecvBuffer()
            }
            if isComplete || error != nil {
                self.teardownInternal()
                return
            }
            self.receiveLoop(on: conn)
        }
    }

    private func processRecvBuffer() {
        while recvBuffer.count >= 4 {
            let i0 = recvBuffer.startIndex
            let b0 = UInt32(recvBuffer[i0])
            let b1 = UInt32(recvBuffer[i0 + 1])
            let b2 = UInt32(recvBuffer[i0 + 2])
            let b3 = UInt32(recvBuffer[i0 + 3])
            let length = Int((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)

            if length < 0 || length > 1_048_576 {
                recvBuffer.removeAll()
                break
            }
            guard recvBuffer.count >= 4 + length else { break }

            let payloadData = recvBuffer.subdata(in: (i0 + 4)..<(i0 + 4 + length))
            recvBuffer.removeSubrange(i0..<(i0 + 4 + length))

            if let message = String(data: payloadData, encoding: .utf8) {
                handleIncomingMessage(message)
            }
        }
    }

    private func handleIncomingMessage(_ msg: String) {
        if msg.hasPrefix("159>>"), let name = extractModelName(from: msg) {
            DispatchQueue.main.async {
                self.tvModelName = name
            }
        }
    }

    private func extractModelName(from text: String) -> String? {
        guard let range = text.range(of: "159>>") else { return nil }
        let rest = String(text[range.upperBound...])
        let parts = rest.components(separatedBy: ">>")
        guard let rawModel = parts.first, !rawModel.isEmpty else { return nil }
        // Simplify e.g. "TCL-CN-MS828-H8800A-UM" -> "TCL H8800A"
        let tokens = rawModel.split(separator: "-").map(String.init)
        if tokens.count >= 4 {
            return "TCL \(tokens[3])"
        }
        return rawModel
    }

    private func startHeartbeat() {
        stopHeartbeat()
        let timer = DispatchSource.makeTimerSource(queue: ioQueue)
        timer.schedule(deadline: .now() + 10, repeating: 10)
        timer.setEventHandler { [weak self] in
            self?.sendRawInternal("150>>")
        }
        timer.resume()
        heartbeatTimer = timer
    }

    private func stopHeartbeat() {
        heartbeatTimer?.cancel()
        heartbeatTimer = nil
    }

    func showToast(_ text: String) {
        DispatchQueue.main.async {
            self.toastWorkItem?.cancel()
            self.statusToast = text
            let item = DispatchWorkItem { [weak self] in
                self?.statusToast = nil
            }
            self.toastWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: item)
        }
    }

    // MARK: - Network Interface Helper

    private func subnetPrefix(from ip: String) -> String? {
        let comps = ip.split(separator: ".")
        guard comps.count == 4 else { return nil }
        return "\(comps[0]).\(comps[1]).\(comps[2])"
    }

    private func detectSubnetPrefix() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            if let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        addr,
                        socklen_t(addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        let ip = String(cString: hostname)
                        if let prefix = subnetPrefix(from: ip) {
                            return prefix
                        }
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return nil
    }
}

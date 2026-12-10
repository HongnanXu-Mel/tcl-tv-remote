import SwiftUI

enum PadMode: String, CaseIterable {
    case dpad = "方向圆盘"
    case touchpad = "触控手势"
}

struct ContentView: View {
    @EnvironmentObject var tv: TVConnectionManager

    @State private var padMode: PadMode = .dpad
    @State private var showSettingsSheet = false
    @State private var showSearchSheet = false
    @State private var showKeyboardSheet = false
    @State private var showMoreSheet = false
    @State private var showPowerConfirm = false

    var body: some View {
        ZStack {
            // Deep obsidian radial background
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.07, blue: 0.13),
                    Color(red: 0.03, green: 0.04, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                headerBar

                quickActionStrip

                modePicker

                Spacer(minLength: 2)

                if padMode == .dpad {
                    CircularDPadView { key in
                        tv.sendKey(key)
                    }
                } else {
                    SwipeTouchpadView(
                        onKey: { tv.sendKey($0) },
                        onMovePointer: { dx, dy in tv.movePointer(dx: dx, dy: dy) },
                        onClickPointer: { tv.clickPointer() }
                    )
                }

                Spacer(minLength: 2)

                navControlRow

                bottomRockersRow
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 14)

            if let toast = tv.statusToast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                        .padding(.bottom, 26)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: tv.statusToast)
                .allowsHitTesting(false)
            }
        }
        .confirmationDialog("确定要关闭电视电源（进入待机）吗？", isPresented: $showPowerConfirm, titleVisibility: .visible) {
            Button("关闭电视电源", role: .destructive) {
                Haptics.heavy()
                tv.sendKey(.power)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("注意：老款 TCL 关机断网后，下次开机需按一次实体电源键唤醒。")
        }
        .sheet(isPresented: $showSettingsSheet) {
            ConnectionSettingsSheet()
                .environmentObject(tv)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSearchSheet) {
            TVBoxSearchSheet()
                .environmentObject(tv)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showKeyboardSheet) {
            KeyboardPushSheet()
                .environmentObject(tv)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showMoreSheet) {
            NumpadAndAppsSheet()
                .environmentObject(tv)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.light()
                showSettingsSheet = true
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 9, height: 9)
                        .shadow(color: statusColor.opacity(0.8), radius: 5)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(tv.isConnected ? tv.tvModelName : (tv.isConnecting ? "正在连接电视…" : "未连接电视"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                        Text(tv.tvIP)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.white.opacity(0.55))
                    }

                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white.opacity(0.5))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }

            Spacer()

            Button {
                Haptics.tap()
                tv.sendKey(.source)
            } label: {
                Image(systemName: "rectangle.on.rectangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            .accessibilityLabel("信源切换")

            Button {
                Haptics.heavy()
                showPowerConfirm = true
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.35, blue: 0.38))
                    .frame(width: 42, height: 42)
                    .background(Color(red: 1.0, green: 0.25, blue: 0.3).opacity(0.16), in: Circle())
                    .overlay(Circle().stroke(Color(red: 1.0, green: 0.35, blue: 0.38).opacity(0.35), lineWidth: 1))
            }
            .accessibilityLabel("电源")
        }
    }

    private var statusColor: Color {
        if tv.isConnected { return Color(red: 0.2, green: 0.86, blue: 0.55) }
        if tv.isConnecting { return .orange }
        return Color(red: 0.95, green: 0.35, blue: 0.35)
    }

    // MARK: - TVBox & Smart Shortcuts

    private var quickActionStrip: some View {
        HStack(spacing: 10) {
            QuickChipButton(icon: "play.tv.fill", title: "TVBox", accent: .cyan) {
                Haptics.tap()
                tv.openTVBox()
            }

            QuickChipButton(icon: "magnifyingglass", title: "搜电影", accent: .blue) {
                Haptics.light()
                showSearchSheet = true
            }

            QuickChipButton(icon: "keyboard", title: "发文字", accent: .indigo) {
                Haptics.light()
                showKeyboardSheet = true
            }

            QuickChipButton(icon: "circle.grid.3x3.fill", title: "数字/应用", accent: .purple) {
                Haptics.light()
                showMoreSheet = true
            }
        }
    }

    private var modePicker: some View {
        Picker("控制模式", selection: $padMode) {
            ForEach(PadMode.allCases, id: \.self) { m in
                Text(m.rawValue).tag(m)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: padMode) { _ in
            Haptics.light()
        }
    }

    // MARK: - Core Navigation Row

    private var navControlRow: some View {
        HStack(spacing: 14) {
            RoundControlButton(icon: "arrow.uturn.backward", label: "返回") {
                tv.sendKey(.back)
            }
            RoundControlButton(icon: "house.fill", label: "主页") {
                tv.sendKey(.home)
            }
            RoundControlButton(icon: "line.3.horizontal", label: "菜单") {
                tv.sendKey(.menu)
            }
            RoundControlButton(icon: "speaker.slash.fill", label: "静音") {
                tv.sendKey(.mute)
            }
        }
    }

    // MARK: - Volume & Channel Rockers

    private var bottomRockersRow: some View {
        HStack(spacing: 18) {
            VerticalRockerView(
                topIcon: "speaker.plus.fill",
                bottomIcon: "speaker.minus.fill",
                centerLabel: "音量",
                onTop: { tv.sendKey(.volUp) },
                onBottom: { tv.sendKey(.volDown) }
            )

            // Center fast-seek / confirm shortcut card for watching movies
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    RepeatableMiniButton(icon: "gobackward.10", title: "快退") {
                        tv.sendKey(.left)
                    }
                    RepeatableMiniButton(icon: "goforward.10", title: "快进") {
                        tv.sendKey(.right)
                    }
                }
                Button {
                    Haptics.tap(.heavy)
                    tv.sendKey(.ok)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "playpause.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text("播放 / 暂停")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(
                        LinearGradient(
                            colors: [Color.cyan.opacity(0.32), Color.blue.opacity(0.25)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.cyan.opacity(0.35), lineWidth: 1)
                    )
                }
            }
            .frame(maxWidth: .infinity)

            VerticalRockerView(
                topIcon: "chevron.up",
                bottomIcon: "chevron.down",
                centerLabel: "频道",
                onTop: { tv.sendKey(.chUp) },
                onBottom: { tv.sendKey(.chDown) }
            )
        }
        .frame(height: 112)
    }
}

// MARK: - Reusable Tactile Controls

struct QuickChipButton: View {
    let icon: String
    let title: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(accent)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(accent.opacity(0.28), lineWidth: 1)
            )
        }
    }
}

struct RoundControlButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        }
    }
}

struct RepeatableIconButton: View {
    let icon: String
    var fontSize: CGFloat = 22
    let action: () -> Void

    @State private var isPressing = false
    @State private var repeatTimer: Timer?

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: fontSize, weight: .bold))
            .foregroundColor(isPressing ? .cyan : .white)
            .frame(width: 68, height: 68)
            .contentShape(Rectangle())
            .scaleEffect(isPressing ? 0.9 : 1.0)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressing else { return }
                        isPressing = true
                        Haptics.tap()
                        action()
                        let timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
                            Haptics.light()
                            action()
                        }
                        repeatTimer = timer
                    }
                    .onEnded { _ in
                        stopRepeat()
                    }
            )
            .onDisappear { stopRepeat() }
    }

    private func stopRepeat() {
        isPressing = false
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}

struct RepeatableMiniButton: View {
    let icon: String
    let title: String
    let action: () -> Void

    @State private var isPressing = false
    @State private var repeatTimer: Timer?

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(isPressing ? .cyan : .white.opacity(0.9))
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
            Color.white.opacity(isPressing ? 0.16 : 0.08),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !isPressing else { return }
                    isPressing = true
                    Haptics.tap()
                    action()
                    repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: true) { _ in
                        Haptics.light()
                        action()
                    }
                }
                .onEnded { _ in
                    isPressing = false
                    repeatTimer?.invalidate()
                    repeatTimer = nil
                }
        )
    }
}

struct VerticalRockerView: View {
    let topIcon: String
    let bottomIcon: String
    let centerLabel: String
    let onTop: () -> Void
    let onBottom: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RepeatableRockerHalf(icon: topIcon, action: onTop)
            Text(centerLabel)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(0.45))
                .padding(.vertical, 2)
            RepeatableRockerHalf(icon: bottomIcon, action: onBottom)
        }
        .frame(width: 72, height: 112)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

struct RepeatableRockerHalf: View {
    let icon: String
    let action: () -> Void

    @State private var isPressing = false
    @State private var timer: Timer?

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(isPressing ? .cyan : .white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressing else { return }
                        isPressing = true
                        Haptics.tap()
                        action()
                        timer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: true) { _ in
                            Haptics.light()
                            action()
                        }
                    }
                    .onEnded { _ in
                        isPressing = false
                        timer?.invalidate()
                        timer = nil
                    }
            )
    }
}

// MARK: - Circular D-Pad

struct CircularDPadView: View {
    let onKey: (TVKey) -> Void
    @State private var okPressed = false

    var body: some View {
        ZStack {
            // Outer glass ring
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.14, green: 0.19, blue: 0.30),
                            Color(red: 0.08, green: 0.11, blue: 0.19)
                        ],
                        center: .center,
                        startRadius: 25,
                        endRadius: 130
                    )
                )
                .frame(width: 246, height: 246)
                .overlay(
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.45), Color.white.opacity(0.1)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.5
                        )
                )
                .shadow(color: Color.black.opacity(0.55), radius: 18, y: 8)

            // Directional buttons (support hold-to-repeat!)
            VStack {
                RepeatableIconButton(icon: "chevron.up") { onKey(.up) }
                Spacer()
                RepeatableIconButton(icon: "chevron.down") { onKey(.down) }
            }
            .frame(width: 246, height: 246)

            HStack {
                RepeatableIconButton(icon: "chevron.left") { onKey(.left) }
                Spacer()
                RepeatableIconButton(icon: "chevron.right") { onKey(.right) }
            }
            .frame(width: 246, height: 246)

            // Center OK button
            Button {
                Haptics.heavy()
                onKey(.ok)
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.18, green: 0.52, blue: 0.85),
                                    Color(red: 0.11, green: 0.30, blue: 0.58)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 96, height: 96)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.32), lineWidth: 1.5)
                        )
                        .shadow(color: Color.cyan.opacity(0.28), radius: 10)

                    Text("确定")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .buttonStyle(.plain)
        }
        .frame(height: 252)
    }
}

// MARK: - Swipe Touchpad & Air-Mouse

struct SwipeTouchpadView: View {
    let onKey: (TVKey) -> Void
    let onMovePointer: (Int, Int) -> Void
    let onClickPointer: () -> Void

    @State private var mouseMode = false
    @State private var lastDrag: CGSize = .zero
    @State private var accumulatedX: CGFloat = 0
    @State private var accumulatedY: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.38), Color.white.opacity(0.1)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                )
                .overlay(
                    VStack(spacing: 8) {
                        Image(systemName: mouseMode ? "cursorarrow.motionlines" : "hand.draw.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.cyan.opacity(0.65))
                        Text(mouseMode ? "鼠标模式：滑动移动电视光标 · 轻点左键" : "手势板：上下左右滑动选片 · 轻点确定")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    .allowsHitTesting(false)
                )
                .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { value in
                            let dx = value.translation.width - lastDrag.width
                            let dy = value.translation.height - lastDrag.height
                            lastDrag = value.translation

                            if mouseMode {
                                onMovePointer(Int(dx * 1.8), Int(dy * 1.8))
                            } else {
                                accumulatedX += dx
                                accumulatedY += dy
                                let threshold: CGFloat = 42
                                if abs(accumulatedX) > abs(accumulatedY) {
                                    if accumulatedX >= threshold {
                                        Haptics.light()
                                        onKey(.right)
                                        accumulatedX = 0
                                        accumulatedY = 0
                                    } else if accumulatedX <= -threshold {
                                        Haptics.light()
                                        onKey(.left)
                                        accumulatedX = 0
                                        accumulatedY = 0
                                    }
                                } else {
                                    if accumulatedY >= threshold {
                                        Haptics.light()
                                        onKey(.down)
                                        accumulatedX = 0
                                        accumulatedY = 0
                                    } else if accumulatedY <= -threshold {
                                        Haptics.light()
                                        onKey(.up)
                                        accumulatedX = 0
                                        accumulatedY = 0
                                    }
                                }
                            }
                        }
                        .onEnded { _ in
                            lastDrag = .zero
                            accumulatedX = 0
                            accumulatedY = 0
                        }
                )
                .simultaneousGesture(
                    TapGesture()
                        .onEnded {
                            Haptics.tap(.heavy)
                            if mouseMode {
                                onClickPointer()
                            } else {
                                onKey(.ok)
                            }
                        }
                )

            Button {
                Haptics.light()
                mouseMode.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: mouseMode ? "cursorarrow" : "dpad")
                    Text(mouseMode ? "鼠标已开" : "切鼠标")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(mouseMode ? .black : .white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(mouseMode ? Color.cyan : Color.white.opacity(0.12), in: Capsule())
                .padding(12)
            }
        }
        .frame(height: 252)
    }
}

// MARK: - Sheets

struct TVBoxSearchSheet: View {
    @EnvironmentObject var tv: TVConnectionManager
    @Environment(\.dismiss) private var dismiss
    @State private var keyword = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.cyan)
                    TextField("输入电影或电视剧名（如：让子弹飞）", text: $keyword)
                        .focused($isFocused)
                        .submitLabel(.search)
                        .onSubmit { triggerSearch() }
                    if !keyword.isEmpty {
                        Button {
                            keyword = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                Button {
                    triggerSearch()
                } label: {
                    Text("立即在电视 TVBox 中搜索")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.blue, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if !tv.searchHistory.isEmpty {
                    HStack {
                        Text("最近搜过")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("清空") {
                            tv.clearSearchHistory()
                        }
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                        ForEach(tv.searchHistory, id: \.self) { item in
                            Button {
                                keyword = item
                                triggerSearch()
                            } label: {
                                Text(item)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: .infinity)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                            }
                        }
                    }
                }

                Spacer()
            }
            .padding(20)
            .navigationTitle("电视极速搜片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    isFocused = true
                }
            }
        }
    }

    private func triggerSearch() {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        Haptics.tap()
        tv.searchTVBox(keyword: q)
        dismiss()
    }
}

struct KeyboardPushSheet: View {
    @EnvironmentObject var tv: TVConnectionManager
    @Environment(\.dismiss) private var dismiss
    @State private var inputText = ""
    @State private var pushMode: Int = 0
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("发送方式", selection: $pushMode) {
                    Text("向电视输入框打字").tag(0)
                    Text("推送视频/磁力链接").tag(1)
                    Text("推送 TVBox 配置源").tag(2)
                }
                .pickerStyle(.segmented)

                TextField(placeholderText, text: $inputText)
                    .focused($isFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                Button {
                    sendNow()
                } label: {
                    Text("发送到电视")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.indigo, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Text("提示：在电视上点开手机号、验证码或密码输入框后，可在此直接粘贴发送。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer()
            }
            .padding(20)
            .navigationTitle("手机键盘输入 / 推送")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    isFocused = true
                }
            }
        }
    }

    private var placeholderText: String {
        switch pushMode {
        case 1: return "粘贴 http / magnet / 网盘分享链接"
        case 2: return "粘贴 TVBox 配置接口 JSON 链接"
        default: return "输入手机号、验证码或任意文字"
        }
    }

    private func sendNow() {
        let val = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !val.isEmpty else { return }
        Haptics.tap()
        switch pushMode {
        case 1:
            tv.pushTVBoxURL(val, mode: .push)
        case 2:
            tv.pushTVBoxURL(val, mode: .api)
        default:
            tv.sendIMEText(val)
        }
        dismiss()
    }
}

struct NumpadAndAppsSheet: View {
    @EnvironmentObject var tv: TVConnectionManager
    @Environment(\.dismiss) private var dismiss

    private let appShortcuts: [(String, String, String)] = [
        ("TVBox 影视", "play.tv.fill", "com.github.tvbox.osc.jun"),
        ("电视卫士清理", "sparkles", "com.tcl.tvweishi"),
        ("TCL 系统设置", "gearshape.fill", "com.tcl.settings"),
        ("网络连接管理", "wifi", "com.tcl.tvos.tvmanager.netmanager")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("常用电视应用一键直达")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(appShortcuts, id: \.2) { item in
                            Button {
                                Haptics.tap()
                                tv.openApp(item.2, displayName: item.0)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: item.1)
                                        .foregroundColor(.cyan)
                                    Text(item.0)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.white)
                                    Spacer()
                                }
                                .padding(14)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                            }
                        }
                    }

                    Text("数字遥控键（电视/工程菜单用）")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(1...9, id: \.self) { n in
                            numButton(n)
                        }
                        Button {
                            Haptics.tap()
                            tv.sendKey(.back)
                        } label: {
                            Text("返回")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white.opacity(0.8))
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                        }

                        numButton(0)

                        Button {
                            Haptics.tap()
                            tv.sendKey(.ok)
                        } label: {
                            Text("确定")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.cyan)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Color.cyan.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("快捷应用与数字键")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func numButton(_ n: Int) -> some View {
        Button {
            Haptics.tap()
            tv.sendNumber(n)
        } label: {
            Text("\(n)")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

struct ConnectionSettingsSheet: View {
    @EnvironmentObject var tv: TVConnectionManager
    @Environment(\.dismiss) private var dismiss
    @State private var ipDraft: String = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("电视局域网 IP 地址")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.secondary)

                HStack(spacing: 10) {
                    TextField("例如 192.168.1.69", text: $ipDraft)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 16, design: .monospaced))
                        .padding(13)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))

                    Button {
                        Haptics.tap()
                        tv.connect(to: ipDraft)
                        dismiss()
                    } label: {
                        Text("连接")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 13)
                            .background(Color.blue, in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                Button {
                    Haptics.tap()
                    tv.scanSubnet()
                } label: {
                    HStack(spacing: 8) {
                        if tv.isScanning {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "dot.radiowaves.left.and.right")
                        }
                        Text(tv.isScanning ? "正在扫描家里 Wi-Fi 下的电视…" : "自动扫描局域网内的 TCL 电视")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.cyan)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(tv.isScanning)

                if !tv.discoveredTVs.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("发现的设备")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)

                        ForEach(tv.discoveredTVs) { item in
                            Button {
                                Haptics.tap()
                                ipDraft = item.ip
                                tv.connect(to: item.ip)
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "tv.fill")
                                        .foregroundColor(.green)
                                    VStack(alignment: .leading) {
                                        Text(item.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(.white)
                                        Text(item.ip)
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text("点击连接")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.cyan)
                                }
                                .padding(12)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }

                Spacer()

                Text("提示：请确保 iPhone 与 TCL 电视连接在同一个家庭 Wi-Fi 下；首次打开弹出「本地网络权限」时请务必点击允许。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            .padding(20)
            .navigationTitle("连接电视设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                ipDraft = tv.tvIP
            }
        }
    }
}

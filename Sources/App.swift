import AppKit
import AVFoundation
import SwiftUI

final class VideoSurface: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resizeAspect
        layer?.actions = ["contents": NSNull()]
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ frame: CGImage?) { layer?.contents = frame }
}

final class Studio: NSObject, ObservableObject, NSWindowDelegate {
    @Published var state = CameraState()
    @Published var starting = false
    @Published var devices: [AVCaptureDevice] = []
    @Published var selection = ""
    @Published var outputOpen = false
    @Published var sound = true
    let preview = VideoSurface()
    private let output = VideoSurface()
    private let camera = Camera()
    private var outputWindow: NSWindow?
    private var soundEffect = NSSound(named: "Glass")

    override init() {
        super.init()
        refresh()
        for event in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(deviceChanged), name: event, object: nil)
        }
        camera.publish = { [weak self] state, frame in
            guard let self else { return }
            if self.starting { self.starting = false }
            if state != self.state { self.state = state }
            self.preview.show(frame)
            self.output.show(frame)
        }
        camera.onSound = { [weak self] in
            guard let self, self.sound else { return }
            self.soundEffect?.stop()
            self.soundEffect?.play()
        }
    }

    @objc private func deviceChanged() { DispatchQueue.main.async { self.refresh() } }

    private func refresh() {
        devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                                    mediaType: .video, position: .unspecified).devices
        if !devices.contains(where: { $0.uniqueID == selection }) {
            selection = devices.first?.uniqueID ?? ""
        }
    }
    func power() {
        guard !starting else { return }
        let running = state.running, id = selection
        starting = true
        camera.queue.async {
            if running { self.camera.stop() }
            else { self.camera.start(deviceID: id.isEmpty ? nil : id) }
        }
    }
    func teleport() { camera.queue.async { self.camera.toggle() } }
    func recapture() { camera.queue.async { self.camera.recapture() } }
    func jump(_ hidden: Bool) { camera.queue.async { self.camera.jump(hidden: hidden) } }

    func toggleOutput() {
        if let outputWindow { outputWindow.close(); return }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Teleport Cam Output"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.borderless)
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        window.hasShadow = false
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.aspectRatio = NSSize(width: 16, height: 9)
        window.contentView = output
        window.delegate = self
        window.center()
        outputWindow = window
        outputOpen = true
        window.orderFront(nil)
    }
    func windowWillClose(_ notification: Notification) {
        outputWindow = nil
        outputOpen = false
    }
}

struct Preview: NSViewRepresentable {
    let surface: VideoSurface
    func makeNSView(context: Context) -> VideoSurface { surface }
    func updateNSView(_ nsView: VideoSurface, context: Context) {}
}

struct Dashboard: View {
    @ObservedObject var studio: Studio
    private let cyan = Color(red: 0.38, green: 0.91, blue: 0.88)
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Teleport Cam", systemImage: "bolt.horizontal.circle.fill")
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
                Spacer()
                Picker("Camera", selection: $studio.selection) {
                    if studio.devices.isEmpty { Text("Mặc định").tag("") }
                    ForEach(studio.devices, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                }.frame(maxWidth: 260).disabled(studio.starting || studio.state.running)
                Button(studio.starting ? "Đang xử lý…" : studio.state.running ? "Tắt camera" : "Bật camera") { studio.power() }
                    .disabled(studio.starting)
            }
            ZStack {
                Preview(surface: studio.preview)
                if !studio.state.running {
                    VStack(spacing: 12) {
                        Image(systemName: "video.slash").font(.system(size: 36, weight: .light))
                        Text(studio.starting ? "Đang mở camera…" : "Camera đang tắt").font(.headline)
                    }.foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 9) {
                Circle().fill(studio.state.running ? cyan : .gray).frame(width: 8, height: 8)
                Text(studio.state.message).font(.callout).textSelection(.enabled)
                Spacer()
            }
            Divider()
            HStack(spacing: 12) {
                Button(action: studio.teleport) {
                    Label(studio.state.hidden ? "Xuất hiện" : "Biến mất", systemImage: "bolt.fill")
                }.buttonStyle(.borderedProminent).tint(cyan).foregroundStyle(.black)
                    .disabled(!studio.state.hasPlate).help("Dịch chuyển (F9)")
                Button(action: studio.recapture) { Label("Chụp nền", systemImage: "timer") }
                    .disabled(!studio.state.running).help("Chụp nền sau 3 giây (⌘B)")
                Toggle("Âm thanh", isOn: $studio.sound).toggleStyle(.checkbox)
                Spacer()
                Button(action: studio.toggleOutput) {
                    Label(studio.outputOpen ? "Đóng đầu ra OBS" : "Mở đầu ra OBS", systemImage: "macwindow.on.rectangle")
                }
            }.controlSize(.large)
        }.padding(22).frame(minWidth: 700, minHeight: 480)
            .background(Color(red: 0.065, green: 0.082, blue: 0.096))
            .preferredColorScheme(.dark)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let studio = Studio()
    private var window: NSWindow!
    private var keyMonitor: Any?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Thoát Teleport Cam", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let effectsItem = NSMenuItem()
        menu.addItem(effectsItem)
        let effects = NSMenu(title: "Hiệu ứng")
        effectsItem.submenu = effects
        for (title, action, key) in [("Dịch chuyển (F9)", #selector(teleport), ""),
                                     ("Ẩn ngay (F10)", #selector(hide), ""),
                                     ("Hiện ngay (F8)", #selector(show), ""),
                                     ("Chụp nền sau 3 giây", #selector(background), "b")] {
            effects.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        NSApp.mainMenu = menu
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 910, height: 650),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Teleport Cam"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: Dashboard(studio: studio))
        window.contentMinSize = NSSize(width: 700, height: 480)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard [100, 101, 109].contains(event.keyCode) else { return event }
            if !event.isARepeat {
                switch event.keyCode {
                case 100: self?.show()
                case 101: self?.teleport()
                default: self?.hide()
                }
            }
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc func teleport() { studio.teleport() }
    @objc func hide() { studio.jump(true) }
    @objc func show() { studio.jump(false) }
    @objc func background() { studio.recapture() }
    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
}

@main
enum TeleportCamApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

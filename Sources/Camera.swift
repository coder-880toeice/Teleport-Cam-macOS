import AppKit
import AVFoundation
import CoreImage
import Vision

struct CameraState: Equatable {
    var running = false
    var hasPlate = false
    var hidden = false
    var message = "Bật camera để bắt đầu."
}

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "cam.teleport.frames", qos: .userInitiated)
    var publish: ((CameraState, CGImage?) -> Void)?
    var onSound: (() -> Void)?
    private let session = AVCaptureSession()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var state = CameraState()
    private var directOutput: DirectOutput?
    private var plate: CIImage?
    private var portal = Portal()
    private var room = EmptyRoom()
    private var latch = GestureLatch()
    private var deadline: Double?
    private var lastScan = -Double.infinity
    private var token = UUID()
    private var lastExtent = CGRect.zero
    private let hand = VNDetectHumanHandPoseRequest()
    private let faces = VNDetectFaceRectanglesRequest()
    private let people = VNDetectHumanRectanglesRequest()
    private let deliveryLock = NSLock()
    private var pendingFrame: (CameraState, CGImage?)?
    private var deliveryScheduled = false

    override init() {
        super.init()
        hand.maximumHandCount = 2
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
            name: .AVCaptureSessionWasInterrupted, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
            name: .AVCaptureSessionRuntimeError, object: session)
    }

    @objc private func interrupted() {
        queue.async {
            guard self.state.running else { return }
            self.stop(message: "Camera bị ngắt. Kiểm tra kết nối rồi bật lại.")
        }
    }

    // Keep at most one frame waiting for the main thread.
    private func send(_ image: CGImage? = nil) {
        deliveryLock.lock()
        pendingFrame = (state, image)
        let schedule = !deliveryScheduled
        deliveryScheduled = true
        deliveryLock.unlock()
        guard schedule else { return }
        DispatchQueue.main.async {
            self.deliveryLock.lock()
            let latest = self.pendingFrame
            self.pendingFrame = nil
            self.deliveryScheduled = false
            self.deliveryLock.unlock()
            if let (state, image) = latest { self.publish?(state, image) }
        }
    }

    func start(deviceID: String?) {
        let request = UUID()
        token = request
        AVCaptureDevice.requestAccess(for: .video) { allowed in
            self.queue.async {
                guard self.token == request else { return }
                guard allowed else {
                    self.stop(message: "Hãy cấp quyền trong Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Camera.")
                    return
                }
                self.configure(deviceID: deviceID)
            }
        }
    }

    private func configure(deviceID: String?) {
        guard let device = deviceID.flatMap(AVCaptureDevice.init(uniqueID:)) ?? AVCaptureDevice.default(for: .video) else {
            stop(message: "Chưa tìm thấy camera. Kết nối camera rồi thử lại.")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.alwaysDiscardsLateVideoFrames = true
            session.beginConfiguration()
            if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                stop(message: "Không mở được camera đã chọn.")
                return
            }
            session.addInput(input)
            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                stop(message: "Camera không cung cấp được hình ảnh.")
                return
            }
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: queue)
            session.commitConfiguration()
            session.startRunning()
            guard session.isRunning else { stop(message: "Camera chưa sẵn sàng. Hãy thử lại."); return }
            directOutput = DirectOutput.start()
            state.running = true
            state.message = "Rời khung hình và giữ camera cố định khoảng 2 giây để chụp nền."
            send()
        } catch { stop(message: error.localizedDescription) }
    }

    func stop(message: String = "Camera đã tắt.") {
        token = UUID()
        directOutput?.stop()
        directOutput = nil
        session.stopRunning()
        session.beginConfiguration()
        session.outputs.forEach { session.removeOutput($0) }
        session.inputs.forEach { session.removeInput($0) }
        session.commitConfiguration()
        resetScene()
        state = CameraState(message: message)
        send()
    }

    private func resetScene() {
        plate = nil
        portal = Portal()
        room = EmptyRoom()
        latch = GestureLatch()
        deadline = nil
        lastScan = -.infinity
        state.hasPlate = false
        state.hidden = false
    }

    func recapture() {
        guard state.running else { return }
        resetScene()
        deadline = ProcessInfo.processInfo.systemUptime + 3
    }

    func toggle(at time: Double = ProcessInfo.processInfo.systemUptime) {
        guard plate != nil, portal.toggle(at: time) else { return }
        state.hidden = portal.hidden
        DispatchQueue.main.async { self.onSound?() }
    }

    func jump(hidden: Bool) {
        guard plate != nil else { return }
        portal.jump(hidden: hidden)
        state.hidden = hidden
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard state.running, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let live = CIImage(cvPixelBuffer: buffer)
        if live.extent != lastExtent {
            if !lastExtent.isEmpty { resetScene() }
            lastExtent = live.extent
        }
        if let deadline {
            state.message = "Rời khung hình · Chụp nền sau \(max(0, Int(ceil(deadline-now)))) giây"
            if now >= deadline { savePlate(live) }
        } else if now - lastScan >= (plate == nil ? 0.24 : 0.11) {
            lastScan = now
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
            if plate == nil {
                do {
                    try handler.perform([people, faces])
                    let vacant = people.results?.isEmpty == true && faces.results?.isEmpty == true
                    state.message = vacant ? "Giữ camera cố định để chụp nền…" : "Rời khung hình để tự chụp nền."
                    if room.ready(samples: Tracking.luma(buffer), vacant: vacant, at: now) { savePlate(live) }
                } catch {
                    room = EmptyRoom()
                    state.message = "Chọn Chụp nền để chụp thủ công sau 3 giây."
                }
            } else {
                do {
                    try handler.perform([faces, hand])
                    let touching = (faces.results ?? []).contains { face in
                        (hand.results ?? []).contains { Tracking.touchesForehead(hand: $0, face: face.boundingBox) }
                    }
                    if latch.update(touching: touching, at: now) { toggle(at: now) }
                    state.message = portal.hidden ? "Đang ẩn · Hạ tay rồi lặp lại cử chỉ để xuất hiện." :
                        "Giữ ngón trỏ và ngón giữa ở trán nửa giây để biến mất."
                } catch {
                    latch = GestureLatch()
                    state.message = "Nhận diện cử chỉ gián đoạn. Dùng F9 để dịch chuyển."
                }
            }
        }
        let result = portal.render(live: live, plate: plate, at: now).oriented(.upMirrored)
        directOutput?.send(result)
        if let frame = context.createCGImage(result, from: result.extent) { send(frame) }
    }

    private func savePlate(_ image: CIImage) {
        guard let copy = context.createCGImage(image, from: image.extent) else { return }
        plate = CIImage(cgImage: copy)
        state.hasPlate = true
        state.message = "Đã chụp nền. Bạn có thể quay lại khung hình."
        deadline = nil
    }
}

import CoreImage
import Vision

struct GestureLatch {
    private var started: Double?
    private var released: Double?
    private var armed = true

    mutating func update(touching: Bool, at time: Double) -> Bool {
        if !touching {
            started = nil
            released = released ?? time
            if time - released! >= 0.30 { armed = true }
            return false
        }
        released = nil
        started = started ?? time
        guard armed, time - started! >= 0.5 else { return false }
        armed = false
        return true
    }
}

struct EmptyRoom {
    private var anchor: [Int] = []
    private var since: Double = 0

    mutating func ready(samples: [Int], vacant: Bool, at time: Double) -> Bool {
        let mean = samples.reduce(0, +) / max(1, samples.count)
        guard vacant, mean > 14, mean < 242 else {
            anchor = []
            return false
        }
        let delta = zip(anchor, samples).reduce(0) { $0 + abs($1.0 - $1.1) }
        if anchor.count != samples.count || delta > 7 * samples.count {
            anchor = samples
            since = time
            return false
        }
        return time - since >= 2
    }
}

enum Tracking {
    static func touchesForehead(hand: VNHumanHandPoseObservation, face: CGRect) -> Bool {
        guard let points = try? hand.recognizedPoints(.all) else { return false }
        func point(_ joint: VNHumanHandPoseObservation.JointName) -> CGPoint? {
            guard let p = points[joint], p.confidence >= 0.32 else { return nil }
            return p.location
        }
        guard let index = point(.indexTip), let middle = point(.middleTip),
              let indexBase = point(.indexMCP), let middleBase = point(.middleMCP),
              let indexMid = point(.indexPIP), let middleMid = point(.middlePIP) else { return false }
        let region = CGRect(x: face.minX - face.width * 0.18, y: face.midY + face.height * 0.04,
                            width: face.width * 1.36, height: face.height * 0.70)
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
            hypot((a.x - b.x) / face.width, (a.y - b.y) / face.height)
        }
        return region.contains(index) && region.contains(middle)
            && distance(index, middle) < 0.58
            && distance(index, indexBase) > 1.28 * distance(indexMid, indexBase)
            && distance(middle, middleBase) > 1.28 * distance(middleMid, middleBase)
    }

    static func luma(_ buffer: CVPixelBuffer) -> [Int] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return [] }
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        let row = CVPixelBufferGetBytesPerRow(buffer)
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        var samples: [Int] = []
        for y in 0..<18 {
            for x in 0..<32 {
                let i = ((2*y+1)*h/36)*row + ((2*x+1)*w/64)*4
                samples.append((Int(pixels[i]) + 6 * Int(pixels[i+1]) + 3 * Int(pixels[i+2])) / 10)
            }
        }
        return samples
    }
}

struct Portal {
    private(set) var hidden = false
    private var began: Double?
    static let duration = 0.48

    mutating func toggle(at time: Double) -> Bool {
        if let began, time - began < Self.duration { return false }
        hidden.toggle()
        began = time
        return true
    }

    mutating func jump(hidden: Bool) {
        self.hidden = hidden
        began = nil
    }

    mutating func render(live: CIImage, plate: CIImage?, at time: Double) -> CIImage {
        guard let plate else { return live }
        let target = hidden ? plate : live
        guard let began else { return target }
        let t = min(1, max(0, (time - began) / Self.duration))
        if t >= 1 {
            self.began = nil
            return target
        }
        let source = hidden ? live : plate
        let mix = source.applyingFilter("CIDissolveTransition", parameters: [
            kCIInputTargetImageKey: target, kCIInputTimeKey: t
        ])
        // Extend the moving foreground into horizontal streaks while leaving the room visible.
        let pulse = sin(.pi * t)
        let streak = live.applyingFilter("CIDifferenceBlendMode", parameters: [kCIInputBackgroundImageKey: plate])
            .applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: live.extent.width * 0.09 * pulse,
                                                        kCIInputAngleKey: 0.07])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0.7*pulse, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1.8*pulse, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 2.8*pulse, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 0.03*pulse, y: 0.06*pulse, z: 0.09*pulse, w: 0)
            ])
        return streak.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: mix])
            .cropped(to: live.extent)
    }
}

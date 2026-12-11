import CoreImage
import Foundation

@main
enum EffectsTests {
    static func main() {
        var gesture = GestureLatch()
        precondition(!gesture.update(touching: true, at: 0))
        precondition(gesture.update(touching: true, at: 0.51))
        precondition(!gesture.update(touching: true, at: 1.7))
        precondition(!gesture.update(touching: false, at: 1.8))
        precondition(!gesture.update(touching: true, at: 1.9))
        precondition(!gesture.update(touching: true, at: 2.5))
        precondition(!gesture.update(touching: false, at: 3))
        precondition(!gesture.update(touching: false, at: 3.4))
        precondition(!gesture.update(touching: true, at: 3.5))
        precondition(gesture.update(touching: true, at: 4.01))

        var room = EmptyRoom()
        let samples = [64, 100, 128]
        precondition(!room.ready(samples: samples, vacant: true, at: 0))
        precondition(!room.ready(samples: samples, vacant: false, at: 2.1))
        precondition(!room.ready(samples: samples, vacant: true, at: 4))
        precondition(!room.ready(samples: [64, 200, 128], vacant: true, at: 5.9))
        precondition(room.ready(samples: [65, 198, 128], vacant: true, at: 8))
        precondition(!room.ready(samples: [0, 1, 1], vacant: true, at: 11))

        let bounds = CGRect(x: 0, y: 0, width: 80, height: 48)
        let scene = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: bounds)
        let empty = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: bounds)
        let context = CIContext()
        func pixel(_ image: CIImage) -> [UInt8] {
            precondition(image.extent == bounds)
            var rgba = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 40, y: 24, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            return rgba
        }
        var portal = Portal()
        func frame(_ t: Double) -> [UInt8] { pixel(portal.render(live: scene, plate: empty, at: t)) }
        let visible = pixel(scene), hidden = pixel(empty)
        precondition(visible != hidden && frame(0) == visible)
        precondition(portal.toggle(at: 1))
        precondition(!portal.toggle(at: 1.1))
        let flash = frame(1.24)
        precondition(flash != hidden && flash != visible)
        precondition(frame(2) == hidden)
        precondition(portal.toggle(at: 3))
        precondition(frame(4) == visible)
        portal.jump(hidden: true)
        precondition(frame(5) == hidden)
        portal.jump(hidden: false)
        precondition(frame(6) == visible)
        print("PASS: gesture hold and release, empty-room capture, transition pixels, instant hide/show")
    }
}

// Test only: the pull request's own test, run without the app around it.
import UIKit
setvbuf(stdout, nil, _IONBF, 0)
var failed = 0
func check(_ ok: Bool, _ line: Int) { if !ok { failed += 1; print("failed at line", line) } }
func XCTAssertTrue(_ v: Bool, line: Int = #line) { check(v, line) }
func XCTAssertFalse(_ v: Bool, line: Int = #line) { check(!v, line) }
func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T, line: Int = #line) { check(a == b, line) }
private extension SubtitleOverlay {
    var caption: UILabel { subviews.compactMap { $0 as? UILabel }.last! }
    var outline: UILabel { subviews.compactMap { $0 as? UILabel }.first! }
    var groups: [SubtitleOverlay] { subviews.compactMap { $0 as? SubtitleOverlay } }
    var images: [UIImageView] {
        subviews.compactMap { $0 as? UIImageView }.filter { !$0.isHidden && $0.image != nil }
    }
    func show(_ events: [SubtitleEvent], at time: Double = 2) {
        setEvents(events)
        update(currentTime: time)
    }
    func style(fontSize: Double? = nil, offset: Double? = nil) {
        applyStyle(textColor: nil, backgroundColor: nil, strokeColor: nil,
                   fontSize: fontSize, fontWeight: nil, verticalOffset: offset)
    }
    func look(strokeColor: Int? = nil, fontWeight: Int? = nil, strokeScale: Double? = nil,
              shadowColor: Int? = nil, fontPath: String? = nil, boldFontPath: String? = nil) {
        applyStyle(textColor: nil, backgroundColor: nil, strokeColor: strokeColor,
                   fontSize: nil, fontWeight: fontWeight, verticalOffset: nil,
                   strokeScale: strokeScale, shadowColor: shadowColor, shadowOffset: 0.08,
                   shadowBlur: 0.05, fontPath: fontPath, boldFontPath: boldFontPath)
    }
}
private func cue(_ text: String, start: Double = 1, end: Double = 3,
                 alignment: Int? = nil, position: CGPoint? = nil) -> SubtitleEvent {
    SubtitleEvent(startTime: start, endTime: end, text: text,
        bitmap: nil, bitmapWidth: 0, bitmapHeight: 0, alignment: alignment, position: position)
}
@MainActor final class Tests {
    private func opacities(_ label: UILabel) -> [UInt8] {
        let pixels = rgba(label)
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }

    private func rgba(_ label: UILabel) -> [UInt8] {
        let (w, h) = (Int(label.bounds.width.rounded(.up)), Int(label.bounds.height.rounded(.up)))
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.translateBy(x: 0, y: CGFloat(h))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            label.drawText(in: label.bounds)
            UIGraphicsPopContext()
        }
        return pixels
    }

    func testOutlineDoesNotShowThroughSeeThroughText() {
        for (background, shadow) in [(0, 0), (0, 0xFF000000), (0x80FFFFFF, 0)] {
            let overlay = SubtitleOverlay(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
            func restyle(text: Int) {
                overlay.applyStyle(textColor: text, backgroundColor: background,
                                   strokeColor: 0xFF000000, fontSize: 48, fontWeight: 700,
                                   verticalOffset: nil, shadowColor: shadow)
                overlay.layoutIfNeeded()
            }
            restyle(text: 0xFFFFFF00)
            overlay.show([cue("Come here")])
            overlay.layoutIfNeeded()
            let letters = opacities(overlay.caption)
            let inside = letters.indices.filter { letters[$0] == 255 }
            XCTAssertFalse(inside.isEmpty)
            let uncut = opacities(overlay.outline)
            XCTAssertTrue(inside.contains { uncut[$0] == 255 })

            restyle(text: 0x66FFFF00)
            let outline = opacities(overlay.outline)
            // The letters over the box, and nothing of the outline, which would add
            // 60 or more. The box itself is drawn a little unevenly.
            let expected = 0x66 + (background >> 24) * (255 - 0x66) / 255
            XCTAssertTrue(inside.allSatisfy { abs(Int(outline[$0]) - expected) <= 30 })
            // Yellow, so all of the blue there comes from the white box.
            let colors = rgba(overlay.outline)
            XCTAssertTrue(inside.allSatisfy {
                abs(Int(colors[$0 * 4]) - expected) <= 30
                    && abs(Int(colors[$0 * 4 + 1]) - expected) <= 30
                    && abs(Int(colors[$0 * 4 + 2]) - (expected - 0x66)) <= 30
            })
            XCTAssertTrue(letters.indices.contains { letters[$0] == 0 && outline[$0] == 255 })
            // Drawn there once, so not a second time by the caption.
            XCTAssertEqual(overlay.caption.alpha, 0)

            // On the smoothed edge of a letter the outline takes up the rest. A seam
            // would take away up to 25.
            if background == 0, shadow == 0 {
                let edges = letters.indices.filter {
                    letters[$0] > 0 && letters[$0] < 255 && uncut[$0] == 255
                }
                XCTAssertFalse(edges.isEmpty)
                XCTAssertTrue(edges.allSatisfy {
                    abs(Int(outline[$0]) - (255 - Int(letters[$0]) * (255 - 0x66) / 255)) <= 8
                })
            }
            restyle(text: 0xFFFFFF00)
            XCTAssertEqual(overlay.caption.alpha, 1)
        }
    }
}
MainActor.assumeIsolated { Tests().testOutlineDoesNotShowThroughSeeThroughText() }
print("failed:", failed)

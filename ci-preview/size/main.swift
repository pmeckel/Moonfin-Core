// Test only: the pull request's own tests, run without the app around them.
import UIKit
import MediaAccessibility
setvbuf(stdout, nil, _IONBF, 0)
var failed = 0, checks = 0
func check(_ ok: Bool, _ line: Int, _ what: String = "") { checks += 1; if !ok { failed += 1; print("failed at line", line, what) } }
func XCTAssertTrue(_ v: Bool, line: Int = #line) { check(v, line) }
func XCTAssertFalse(_ v: Bool, line: Int = #line) { check(!v, line) }
func XCTAssertNil(_ v: Any?, line: Int = #line) { check(v == nil, line) }
func XCTAssertEqual(_ a: CGFloat, _ b: CGFloat, accuracy: CGFloat, line: Int = #line) { check(abs(a - b) <= accuracy, line, "\(a) instead of \(b)") }
func XCTAssertGreaterThan(_ a: CGFloat, _ b: CGFloat, line: Int = #line) { check(a > b, line) }
func XCTAssertLessThan(_ a: CGFloat, _ b: CGFloat, line: Int = #line) { check(a < b, line) }
@MainActor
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
    private func font(_ label: UILabel) -> UIFont {
        label.attributedText!.attribute(.font, at: 0, effectiveRange: nil) as! UIFont
    }
    private func shadow(_ label: UILabel) -> NSShadow? {
        label.attributedText!.attribute(.shadow, at: 0, effectiveRange: nil) as? NSShadow
    }
    func testSecondaryShrinksBelowTheUsualFloorInTheSystemStyle() {
        let canvas = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let (primary, secondary) = (SubtitleOverlay(frame: canvas), SubtitleOverlay(frame: canvas))
        func size(_ fontSize: Double?) -> CGFloat {
            secondary.applySecondaryStyle(from: primary, fontSize: fontSize, textColor: nil)
            secondary.show([cue("Secondary")])
            return font(secondary.caption).pointSize
        }
        XCTAssertEqual(size(9), 24, accuracy: 0.01)
        primary.applySystemCaptionStyle()
        // Half of a system size of 75%.
        XCTAssertEqual(size(9), 9 / 24 * 55, accuracy: 0.01)
        // Positioned captions are drawn by overlays of their own.
        secondary.show([cue("Top", alignment: 8), cue("Bottom", alignment: 2)])
        XCTAssertFalse(secondary.groups.isEmpty)
        for group in secondary.groups {
            XCTAssertEqual(font(group.caption).pointSize, 9 / 24 * 55, accuracy: 0.01)
        }
        primary.style(fontSize: 24)
        XCTAssertEqual(size(9), 24, accuracy: 0.01)
    }
    func testSystemEdgeStylesUseTheOutlineOrTheShadow() {
        func overlay(_ edge: MACaptionAppearanceTextEdgeStyle) -> SubtitleOverlay {
            let overlay = SubtitleOverlay(frame: CGRect(x: 0, y: 0, width: 800, height: 400))
            // Start from the opposite look, so a style that changes nothing fails.
            overlay.look(strokeColor: edge == .uniform ? 0 : 0xFF000000,
                         shadowColor: 0xCC000000)
            overlay.applyTextEdgeStyle(edge)
            overlay.show([cue("Edge")])
            return overlay
        }
        func outlined(_ overlay: SubtitleOverlay) -> Bool {
            overlay.outline.attributedText!.attribute(
                .strokeWidth, at: 0, effectiveRange: nil) != nil
        }
        XCTAssertTrue(outlined(overlay(.uniform)))
        XCTAssertNil(shadow(overlay(.uniform).outline))
        XCTAssertFalse(outlined(overlay(.none)))
        XCTAssertNil(shadow(overlay(.none).caption))
        XCTAssertGreaterThan(shadow(overlay(.raised).caption)?.shadowOffset.height ?? 0, 0)
        XCTAssertLessThan(shadow(overlay(.depressed).caption)?.shadowOffset.height ?? 0, 0)
        XCTAssertGreaterThan(shadow(overlay(.dropShadow).caption)?.shadowBlurRadius ?? 0, 0)
    }
}
MainActor.assumeIsolated {
    let t = Tests()
    t.testSecondaryShrinksBelowTheUsualFloorInTheSystemStyle()
    t.testSystemEdgeStylesUseTheOutlineOrTheShadow()
}
print("checks:", checks, "failed:", failed)

// Test only: renders subtitles and checks that no outline lies inside see-through letters.
import Foundation
import CoreGraphics
import ImageIO
#if canImport(UIKit)
import UIKit
#else
import AppKit
_ = NSApplication.shared
#endif

setvbuf(stdout, nil, _IONBF, 0)
let (out, fonts) = (CommandLine.arguments[1], CommandLine.arguments[2])
let size = CGSize(width: 1920, height: 1080)
let (w, h) = (1920, 260)  // Only the bottom strip, where the text sits.

@MainActor func pixels(_ view: PlatformView, backdrop: Bool) -> ([UInt8], CGImage) {
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let image = data.withUnsafeMutableBytes { buffer -> CGImage in
        let context = CGContext(data: buffer.baseAddress, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        if backdrop {
            context.setFillColor(CGColor(red: 0.8, green: 0.7, blue: 0.85, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        #if canImport(UIKit)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        view.layer.render(in: context)
        #else
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1920, pixelsHigh: 1080,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        view.cacheDisplay(in: view.bounds, to: rep)
        context.draw(rep.cgImage!, in: CGRect(origin: .zero, size: size))
        #endif
        return context.makeImage()!
    }
    return (data, image)
}

func save(_ image: CGImage, _ name: String) {
    let url = URL(fileURLWithPath: out).appendingPathComponent(name + ".png") as CFURL
    let file = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(file, image, nil)
    CGImageDestinationFinalize(file)
}

@MainActor func run() -> Int {
    var failed = 0
    for font in ["system", "Roboto-Bold", "Literata-SemiBold", "Rajdhani-Bold", "Orbitron-Bold", "ArchivoNarrow-Bold"] {
        let path = font == "system" ? "" : "\(fonts)/\(font).ttf"
        for (mode, background, shadow) in [("plain", 0, 0), ("shadow", 0, 0xFF000000), ("box", 0x80FFFFFF, 0)] {
            let overlay = SubtitleOverlay(frame: CGRect(origin: .zero, size: size))
            func style(_ text: Int) {
                overlay.applyStyle(textColor: text, backgroundColor: background, strokeColor: 0xFF000000,
                    fontSize: 48, fontWeight: 700, verticalOffset: 0.04, shadowColor: shadow,
                    shadowOffset: 0.08, shadowBlur: 0.05, fontPath: path, boldFontPath: path)
                #if canImport(UIKit)
                overlay.setNeedsLayout(); overlay.layoutIfNeeded()
                #else
                overlay.needsLayout = true; overlay.layoutSubtreeIfNeeded()
                #endif
            }
            style(0xFFFFFF00)
            var event = SubtitleEvent(startTime: 0, endTime: 9, text: "Come over here, italic a e g",
                                      bitmap: nil, bitmapWidth: 0, bitmapHeight: 0)
            event.styledRuns = [("Come over here, ", false), ("italic a e g", true)].map {
                SubtitleStyledRun(text: $0.0, isBold: true, isItalic: $0.1, isUnderlined: false, isStruckThrough: false)
            }
            overlay.setEvents([event]); overlay.update(currentTime: 1)
            style(0xFFFFFF00)
            let labels = overlay.subviews.filter { !$0.isHidden }
            let (outline, caption) = (labels[0], labels[1])
            func alpha(_ hidden: PlatformView) -> [UInt8] {
                hidden.isHidden = true
                defer { hidden.isHidden = false }
                let data = pixels(overlay, backdrop: false).0
                return stride(from: 3, to: data.count, by: 4).map { data[$0] }
            }
            let letters = alpha(outline)
            let before = alpha(caption)
            save(pixels(overlay, backdrop: true).1, "\(font)-\(mode)-100")
            style(0x66FFFF00)
            let after = alpha(caption)
            save(pixels(overlay, backdrop: true).1, "\(font)-\(mode)-40")
            let inside = letters.indices.filter { letters[$0] == 255 }
            // The box as drawn, away from the letters: its most common opacity.
            func boxOpacity(_ data: [UInt8]) -> Int {
                var counts = [Int](repeating: 0, count: 256)
                for i in data.indices where letters[i] == 0 && data[i] > 0 && data[i] < 250 { counts[Int(data[i])] += 1 }
                return background == 0 ? 0 : counts.indices.max { counts[$0] < counts[$1] }!
            }
            let box = boxOpacity(before)
            let boxAfter = boxOpacity(after)
            let solidBefore = inside.filter { Int(before[$0]) > box + 8 }.count
            let leftover = inside.filter { abs(Int(after[$0]) - box) > 8 }.count
            let ring = letters.indices.filter { letters[$0] == 0 && after[$0] > 240 }.count
            let good = !inside.isEmpty && solidBefore > 0 && leftover == 0 && ring > 0 && abs(box - boxAfter) <= 2
            if !good { failed += 1 }
            print(good ? "ok  " : "FAIL", font, mode, "inside", inside.count,
                  "outline inside: solid text", solidBefore, "see-through", leftover, "ring", ring,
                  "box", background >> 24, "drawn", box, "after", boxAfter)
        }
    }
    return failed
}

let failed = MainActor.assumeIsolated { run() }
print("failed:", failed)
exit(failed == 0 ? 0 : 3)

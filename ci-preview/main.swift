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

#if !canImport(UIKit)
/// cacheDisplay draws a plain label twice, so its letters are drawn here once.
@MainActor func lettersOnce(_ label: NSTextField) -> [UInt8] {
    var data = [UInt8](repeating: 0, count: w * h * 4)
    data.withUnsafeMutableBytes { buffer in
        let context = CGContext(data: buffer.baseAddress, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: label.frame.minX, y: size.height - label.frame.minY)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        label.cell!.draw(withFrame: label.bounds, in: label)
        NSGraphicsContext.restoreGraphicsState()
    }
    return stride(from: 3, to: data.count, by: 4).map { data[$0] }
}
#endif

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
            func style(_ text: Int, stroke: Int = 0xFF000000) {
                overlay.applyStyle(textColor: text, backgroundColor: background, strokeColor: stroke,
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
            func alpha(_ hidden: PlatformView?) -> [UInt8] {
                hidden?.isHidden = true
                defer { hidden?.isHidden = false }
                let data = pixels(overlay, backdrop: false).0
                return stride(from: 3, to: data.count, by: 4).map { data[$0] }
            }
            #if canImport(UIKit)
            let letters = alpha(outline)
            #else
            let letters = lettersOnce(caption as! NSTextField)
            let twice = zip(letters, alpha(outline)).map { abs(255 - (255 - Int($0)) * (255 - Int($0)) / 255 - Int($1)) }.max()!
            print("     letters drawn twice by the capture, largest difference", twice)
            #endif
            let before = alpha(caption)
            save(pixels(overlay, backdrop: true).1, "\(font)-\(mode)-100")
            style(0x66FFFF00)
            let after = alpha(nil)  // Everything, as it reaches the screen.
            save(pixels(overlay, backdrop: true).1, "\(font)-\(mode)-40")
            let inside = letters.indices.filter { letters[$0] == 255 }
            // Without an outline this copy is the background box alone.
            style(0x66FFFF00, stroke: 0)
            let box = alpha(caption)
            let solidBefore = inside.filter { Int(before[$0]) > Int(box[$0]) + 8 }.count
            // Black outline left over a box (drawn at 128 to 192) differs by 63 steps or
            // more. The tvOS box itself is noisy by up to 16, so split the difference.
            let off = inside.map { abs(Int(after[$0]) - (0x66 + Int(box[$0]) * 153 / 255)) }
            let leftover = off.filter { $0 > 32 }.count
            let ring = letters.indices.filter { letters[$0] == 0 && after[$0] > 240 }.count
            // Edge pixels the outline fills: it should take up what the letter leaves.
            let edges = mode != "plain" ? [] : letters.indices.filter { letters[$0] > 0 && letters[$0] < 255 && before[$0] == 255 }
            let gaps = edges.map { 255 - Int(letters[$0]) * 153 / 255 - Int(after[$0]) }
            let seam = gaps.filter { abs($0) > 8 }.count
            if mode == "plain" { print("     edges", edges.count, "off by more than 8:", seam, "most missing", gaps.max() ?? -1, "most extra", -(gaps.min() ?? 1)) }
            let good = !inside.isEmpty && solidBefore > 0 && leftover == 0 && ring > 0 && seam == 0 && (mode != "plain" || !edges.isEmpty)
            if !good { failed += 1 }
            print(good ? "ok  " : "FAIL", font, mode, "inside", inside.count,
                  "outline inside: solid text", solidBefore, "see-through", leftover, "ring", ring,
                  "box", background >> 24, "drawn", box.max()!,
                  "box inside", inside.map { box[$0] }.min() ?? 0, "to", inside.map { box[$0] }.max() ?? 0,
                  "largest difference", off.max() ?? -1, "above 2:", off.filter { $0 > 2 }.count)
        }
    }
    return failed
}

/// The outline should reach as far above the sharp tops of M as below its flat feet.
@MainActor func spikes() -> Int {
    var failed = 0
    let path = "\(fonts)/Roboto-Regular.ttf"
    for (name, text) in [("solid", 0xFFFFFF00), ("see-through", 0x66FFFF00)] {
        let overlay = SubtitleOverlay(frame: CGRect(origin: .zero, size: size))
        overlay.applyStyle(textColor: text, backgroundColor: 0, strokeColor: 0xFF000000,
            fontSize: 48, fontWeight: 400, verticalOffset: 0.08, strokeScale: 2, shadowColor: 0,
            shadowOffset: 0, shadowBlur: 0, fontPath: path, boldFontPath: path)
        overlay.setEvents([SubtitleEvent(startTime: 0, endTime: 9, text: "MMM",
            bitmap: nil, bitmapWidth: 0, bitmapHeight: 0)])
        overlay.update(currentTime: 1)
        #if canImport(UIKit)
        overlay.setNeedsLayout(); overlay.layoutIfNeeded()
        #else
        overlay.needsLayout = true; overlay.layoutSubtreeIfNeeded()
        #endif
        let labels = overlay.subviews.filter { !$0.isHidden }
        func rows(hiding hidden: PlatformView) -> (Int, Int) {
            hidden.isHidden = true
            defer { hidden.isHidden = false }
            // See-through letters are drawn with the outline, but measured here.
            #if canImport(UIKit)
            labels[1].alpha = 1
            #else
            labels[1].alphaValue = 1
            #endif
            let data = pixels(overlay, backdrop: false).0
            let inked = (0..<h).filter { y in (0..<w).contains { data[(y * w + $0) * 4 + 3] > 64 } }
            return (inked.first ?? -1, inked.last ?? -1)
        }
        let (letters, outline) = (rows(hiding: labels[0]), rows(hiding: labels[1]))
        let (above, below) = (letters.0 - outline.0, outline.1 - letters.1)
        save(pixels(overlay, backdrop: true).1, "spikes-\(name)")
        let good = letters.0 > 0 && outline.0 > 0 && below > 0 && above > 0 && above <= below + 3
        if !good { failed += 1 }
        print(good ? "ok  " : "FAIL", "spikes", name, "outline above", above, "below", below,
              "letters", letters, "outline", outline)
    }
    return failed
}

let failed = MainActor.assumeIsolated { run() + spikes() }
print("failed:", failed)
exit(failed == 0 ? 0 : 3)

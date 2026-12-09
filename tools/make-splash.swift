// SPDX-License-Identifier: GPL-3.0-or-later
// Lystok splash screens for the Kindle Oasis 3 panel: 1264x1680, 8-bit grey PNG (what eips reads).
// usage: swift tools/make-splash.swift <version> <out-dir>   -> splash-start.png, splash-stop.png
import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let version = args.count > 1 ? args[1] : "0.0.0"
let outDir = args.count > 2 ? args[2] : "."
let W = 1264, H = 1680

func line(_ ctx: CGContext, _ text: String, _ fontName: String, _ size: CGFloat, _ grey: CGFloat, _ y: CGFloat) {
    let font = CTFontCreateWithName(fontName as CFString, size, nil)
    let color = CGColor(gray: grey, alpha: 1)
    let s = NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color])
    let l = CTLineCreateWithAttributedString(s)
    let w = CTLineGetTypographicBounds(l, nil, nil, nil)
    ctx.textPosition = CGPoint(x: (CGFloat(W) - CGFloat(w)) / 2, y: CGFloat(H) - y)
    CTLineDraw(l, ctx)
}

func render(_ status: String, _ hint: String, _ file: String) {
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    // a leaf: two arcs, the mark of the project
    ctx.setStrokeColor(gray: 0, alpha: 1); ctx.setLineWidth(10)
    let cx = CGFloat(W) / 2, cy = CGFloat(H) - 430
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: cx, y: cy - 150))
    leaf.addQuadCurve(to: CGPoint(x: cx, y: cy + 150), control: CGPoint(x: cx + 170, y: cy))
    leaf.addQuadCurve(to: CGPoint(x: cx, y: cy - 150), control: CGPoint(x: cx - 170, y: cy))
    ctx.addPath(leaf); ctx.strokePath()
    ctx.move(to: CGPoint(x: cx, y: cy - 190)); ctx.addLine(to: CGPoint(x: cx, y: cy + 120)); ctx.strokePath()
    line(ctx, "Lystok", "Georgia-Bold", 150, 0, 760)
    line(ctx, "Android 8.1 for the Kindle Oasis 3", "Georgia", 44, 0.25, 850)
    line(ctx, status, "Georgia-Italic", 56, 0, 1060)
    line(ctx, hint, "Georgia", 34, 0.35, 1140)
    line(ctx, "v\(version)  ·  by Yurii Mykhailyk  ·  GPL-3.0", "Georgia", 30, 0.4, 1560)
    line(ctx, "Not affiliated with Amazon. Kindle is a trademark of Amazon.com, Inc.", "Georgia", 24, 0.5, 1610)
    let img = ctx.makeImage()!
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(file) as CFURL
    let dst = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dst, img, nil); CGImageDestinationFinalize(dst)
    print(file)
}
render("Starting Android…", "about a minute; the screen stays like this until Android is up", "splash-start.png")
render("Returning to the Kindle…", "Android is stopping; the Kindle library comes back in about 40 s", "splash-stop.png")

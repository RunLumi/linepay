// Compose v4 App Store screenshots: bold Oxide canvas, large localized headline, unedited capture.
//
//   swift scripts/compose-store-screenshots-v4.swift CAPTIONS.json RAW_DIR OUT_DIR [WIDTHxHEIGHT]
//
// The optional size (default 1320x2868, the App Store 6.9-inch bucket) sets the output canvas;
// Google Play phone screenshots use 1080x1920 because Play allows at most a 2:1 aspect ratio.
// The layout is drawn at a 1320-point design width and scaled to the requested width.
//
// CAPTIONS.json: {"locale": "de-DE", "frames": [{"id", "raw", "headline", "caption", "qualifier"}]}
// Pixels inside each raw capture are never edited; it is only scaled, rounded and framed.
// AppKit/CoreText does the text shaping so Arabic, Hebrew, Indic, Thai and CJK render correctly.
import AppKit
import Foundation

struct Frame: Decodable {
    let id: String
    let raw: String
    let headline: String
    let caption: String
    let qualifier: String?
}

struct Captions: Decodable {
    let locale: String
    let frames: [Frame]
}

enum Layout {
    static let size = CGSize(width: 1320, height: 2868)  // 6.9-inch portrait bucket
    static let margin: CGFloat = 80
    static let shotWidth: CGFloat = 1000
    static let bezel: CGFloat = 22
    static let radius: CGFloat = 96
    static let top: CGFloat = 170
}

enum Palette {
    static let top = NSColor(srgbRed: 0x0E / 255, green: 0x74 / 255, blue: 0x6C / 255, alpha: 1)
    static let bottom = NSColor(srgbRed: 0x06 / 255, green: 0x33 / 255, blue: 0x30 / 255, alpha: 1)
    static let glow = NSColor(srgbRed: 0x55 / 255, green: 0xC9 / 255, blue: 0xBE / 255, alpha: 0.35)
    static let headline = NSColor(srgbRed: 0xFB / 255, green: 0xFA / 255, blue: 0xF6 / 255, alpha: 1)
    static let caption = NSColor(srgbRed: 0xBF / 255, green: 0xEE / 255, blue: 0xE8 / 255, alpha: 1)
    static let accent = NSColor(srgbRed: 0xE4 / 255, green: 0x8A / 255, blue: 0x59 / 255, alpha: 1)
    static let bezel = NSColor(srgbRed: 0x11 / 255, green: 0x14 / 255, blue: 0x17 / 255, alpha: 1)
}

func paragraph(rtl: Bool) -> NSMutableParagraphStyle {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
    style.lineBreakMode = .byWordWrapping
    style.lineHeightMultiple = 1.02
    return style
}

/// Largest font size (down to `minimum`) whose wrapped text fits in `maxLines` lines of `width`.
func fittedText(
    _ text: String, size: CGFloat, minimum: CGFloat, weight: NSFont.Weight,
    color: NSColor, width: CGFloat, maxLines: Int, rtl: Bool
) -> NSAttributedString {
    var current = size
    while true {
        let font = NSFont.systemFont(ofSize: current, weight: weight)
        let string = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph(rtl: rtl),
            .kern: weight == .heavy ? -1.2 : 0,
        ])
        let height = string.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height
        let lineHeight = font.ascender - font.descender + font.leading
        if height <= lineHeight * CGFloat(maxLines) * 1.08 || current <= minimum { return string }
        current -= 4
    }
}

func measure(_ string: NSAttributedString, width: CGFloat) -> CGFloat {
    ceil(string.boundingRect(
        with: CGSize(width: width, height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading]
    ).height)
}

func compose(frame: Frame, rawDir: URL, out: URL, rtl: Bool, canvas: CGSize) throws {
    guard let shot = NSImage(contentsOf: rawDir.appendingPathComponent(frame.raw)),
        let shotRep = shot.representations.first
    else { throw NSError(domain: "compose", code: 1, userInfo: [NSLocalizedDescriptionKey: "missing \(frame.raw)"]) }
    // Draw in design points (1320 wide) and scale to the requested pixel canvas.
    let scale = canvas.width / Layout.size.width
    let W = Layout.size.width, H = (canvas.height / scale).rounded()
    guard let cg = CGContext(
        data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw NSError(domain: "compose", code: 2) }
    NSGraphicsContext.saveGraphicsState()
    // AppKit's origin is bottom-left; flip so layout reads top-down.
    cg.translateBy(x: 0, y: canvas.height)
    cg.scaleBy(x: scale, y: -scale)
    let flipped = NSGraphicsContext(cgContext: cg, flipped: true)
    NSGraphicsContext.current = flipped

    NSGradient(starting: Palette.top, ending: Palette.bottom)!
        .draw(in: CGRect(x: 0, y: 0, width: W, height: H), angle: 90)
    NSGradient(colors: [Palette.glow, Palette.glow.withAlphaComponent(0)])!
        .draw(fromCenter: CGPoint(x: W * 0.5, y: H * 0.62), radius: 0,
              toCenter: CGPoint(x: W * 0.5, y: H * 0.62), radius: W * 0.75, options: [])

    let textWidth = W - Layout.margin * 2
    var y = Layout.top
    let headline = fittedText(frame.headline, size: 124, minimum: 72, weight: .heavy,
                              color: Palette.headline, width: textWidth, maxLines: 2, rtl: rtl)
    let headlineHeight = measure(headline, width: textWidth)
    headline.draw(with: CGRect(x: Layout.margin, y: y, width: textWidth, height: headlineHeight),
                  options: [.usesLineFragmentOrigin, .usesFontLeading])
    y += headlineHeight + 34

    Palette.accent.setFill()
    NSBezierPath(roundedRect: CGRect(x: W / 2 - 60, y: y, width: 120, height: 10), xRadius: 5, yRadius: 5).fill()
    y += 10 + 38

    let caption = fittedText(frame.caption, size: 54, minimum: 38, weight: .medium,
                             color: Palette.caption, width: textWidth, maxLines: 2, rtl: rtl)
    let captionHeight = measure(caption, width: textWidth)
    caption.draw(with: CGRect(x: Layout.margin, y: y, width: textWidth, height: captionHeight),
                 options: [.usesLineFragmentOrigin, .usesFontLeading])
    y += captionHeight + 22

    if let qualifier = frame.qualifier, !qualifier.isEmpty {
        let small = fittedText(qualifier, size: 32, minimum: 24, weight: .regular,
                               color: Palette.caption.withAlphaComponent(0.78), width: textWidth,
                               maxLines: 2, rtl: rtl)
        let smallHeight = measure(small, width: textWidth)
        small.draw(with: CGRect(x: Layout.margin, y: y, width: textWidth, height: smallHeight),
                   options: [.usesLineFragmentOrigin, .usesFontLeading])
        y += smallHeight
    }
    y += 64

    // Device: the capture keeps its aspect ratio and bleeds off the bottom edge.
    let aspect = CGFloat(shotRep.pixelsHigh) / CGFloat(shotRep.pixelsWide)
    let shotRect = CGRect(x: (W - Layout.shotWidth) / 2, y: y,
                          width: Layout.shotWidth, height: Layout.shotWidth * aspect)
    let body = shotRect.insetBy(dx: -Layout.bezel, dy: -Layout.bezel)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    shadow.shadowBlurRadius = 70
    shadow.shadowOffset = CGSize(width: 0, height: 30)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    Palette.bezel.setFill()
    NSBezierPath(roundedRect: body, xRadius: Layout.radius + Layout.bezel,
                 yRadius: Layout.radius + Layout.bezel).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: shotRect, xRadius: Layout.radius, yRadius: Layout.radius).addClip()
    shot.draw(in: shotRect, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    guard let image = cg.makeImage(),
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw NSError(domain: "compose", code: 3) }
    try png.write(to: out.appendingPathComponent(frame.id + ".png"))
}

let args = CommandLine.arguments
guard args.count == 4 || args.count == 5 else {
    FileHandle.standardError.write("usage: compose-store-screenshots-v4.swift CAPTIONS.json RAW_DIR OUT_DIR [WIDTHxHEIGHT]\n".data(using: .utf8)!)
    exit(2)
}
let canvas: CGSize = {
    guard args.count == 5 else { return Layout.size }
    let parts = args[4].split(separator: "x").compactMap { Double($0) }
    guard parts.count == 2, parts[0] >= 320, parts[1] >= 320 else {
        FileHandle.standardError.write("size must look like 1080x1920\n".data(using: .utf8)!)
        exit(2)
    }
    return CGSize(width: parts[0], height: parts[1])
}()
do {
    let captions = try JSONDecoder().decode(Captions.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
    let out = URL(fileURLWithPath: args[3], isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let rtl = ["ar", "he", "iw", "fa", "ur"].contains { captions.locale.hasPrefix($0) }
    for frame in captions.frames {
        try compose(frame: frame, rawDir: URL(fileURLWithPath: args[2], isDirectory: true), out: out, rtl: rtl, canvas: canvas)
        print("\(captions.locale) \(frame.id)")
    }
} catch {
    FileHandle.standardError.write("compose failed: \(error.localizedDescription)\n".data(using: .utf8)!)
    exit(1)
}

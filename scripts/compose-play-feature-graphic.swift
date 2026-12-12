// Compose localized Google Play feature graphics (1024x500) from the iOS header art.
//
//   swift scripts/compose-play-feature-graphic.swift ART.png ICON.png METADATA_DIR CAPTIONS_DIR OUT_DIR
//
// For every CAPTIONS_DIR/<language>.json it writes OUT_DIR/<language>/feature-graphic.png:
//   - headline and line under it: frame "01-paycheck-check" headline and caption, already
//     translated and checked by check_captions.py;
//   - name line: "Paycheck Audit"; subtitle: the text after "Paycheck Audit: " in
//     METADATA_DIR/<language>.json's title (left out when the title has no subtitle).
// Right-to-left languages mirror the art and put the text on the right.
// AppKit/CoreText does the text shaping so Arabic, Hebrew, Indic, Thai and CJK render correctly.
import AppKit
import Foundation

struct Frame: Decodable { let id: String; let headline: String; let caption: String }
struct Captions: Decodable { let locale: String; let frames: [Frame] }
struct Listing: Decodable { let title: String }

enum Layout {
    static let size = CGSize(width: 1024, height: 500)
    static let crop = CGRect(x: 2760 - 2417, y: 120, width: 2417, height: 1180)  // in the art's pixels
    static let edge: CGFloat = 54
    static let textWidth: CGFloat = 430
    static let brand = "Paycheck Audit"
}

enum Palette {
    static let scrim = NSColor(srgbRed: 4 / 255, green: 46 / 255, blue: 44 / 255, alpha: 1)
    static let headline = NSColor(srgbRed: 0xFB / 255, green: 0xFA / 255, blue: 0xF6 / 255, alpha: 1)
    static let caption = NSColor(srgbRed: 0xBF / 255, green: 0xEE / 255, blue: 0xE8 / 255, alpha: 1)
    static let accent = NSColor(srgbRed: 0xE4 / 255, green: 0x8A / 255, blue: 0x59 / 255, alpha: 1)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("compose-play-feature-graphic: \(message)\n".data(using: .utf8)!)
    exit(1)
}

func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, rtl: Bool) -> NSAttributedString {
    let style = NSMutableParagraphStyle()
    style.alignment = rtl ? .right : .left
    style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
    style.lineBreakMode = .byWordWrapping
    style.lineHeightMultiple = 1.0
    return NSAttributedString(string: s, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style,
    ])
}

func height(_ s: NSAttributedString, width: CGFloat) -> CGFloat {
    ceil(s.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                        options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
}

/// Widths of the wrapped lines of `s` at `width`.
func lineWidths(_ s: NSAttributedString, width: CGFloat) -> [CGFloat] {
    let setter = CTFramesetterCreateWithAttributedString(s)
    let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 10_000), transform: nil)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil)
    let lines = CTFrameGetLines(frame) as! [CTLine]
    return lines.map { CGFloat(CTLineGetTypographicBounds($0, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth($0)) }
}

/// Largest size (down to `minimum`) whose wrapped text fits in `maxLines` lines of `width`
/// without leaving a short orphan (a last line under a third of the one before it).
func fitted(_ s: String, size: CGFloat, minimum: CGFloat, weight: NSFont.Weight, color: NSColor,
            width: CGFloat, maxLines: Int, rtl: Bool) -> NSAttributedString {
    var current = size
    while true {
        let string = text(s, size: current, weight: weight, color: color, rtl: rtl)
        let font = NSFont.systemFont(ofSize: current, weight: weight)
        let line = font.ascender - font.descender + font.leading
        let widths = lineWidths(string, width: width)
        let orphan = widths.count > 1 && widths[widths.count - 1] < widths[widths.count - 2] / 3
        let fits = height(string, width: width) <= line * CGFloat(maxLines) * 1.12
        if (fits && !orphan) || current <= minimum { return string }
        current -= 1
    }
}

func compose(art: NSImage, icon: NSImage, headline: String, caption: String, subtitle: String?,
             rtl: Bool, out: URL) throws {
    let W = Layout.size.width, H = Layout.size.height
    guard let cg = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { fail("no bitmap context") }
    NSGraphicsContext.saveGraphicsState()
    cg.translateBy(x: 0, y: H)
    cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

    // Art: the same crop as the English graphic; mirrored for right-to-left languages.
    NSGraphicsContext.saveGraphicsState()
    if rtl {
        let flip = NSAffineTransform()
        flip.translateX(by: W, yBy: 0)
        flip.scaleX(by: -1, yBy: 1)
        flip.concat()
    }
    let artHeight = art.size.height
    let source = CGRect(x: Layout.crop.minX, y: artHeight - Layout.crop.maxY,
                        width: Layout.crop.width, height: Layout.crop.height)
    art.draw(in: CGRect(x: 0, y: 0, width: W, height: H), from: source, operation: .copy, fraction: 1,
             respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    // Scrim behind the text: strong at the text edge, gone by 60% of the width.
    let stops = (0...12).map { i -> (NSColor, CGFloat) in
        let t = CGFloat(i) / 12
        let alpha = pow(max(0, 1 - t), 1.3) * 215 / 255
        return (Palette.scrim.withAlphaComponent(alpha), t * 0.6)
    }
    let gradient = NSGradient(colors: stops.map(\.0), atLocations: stops.map(\.1), colorSpace: .sRGB)!
    gradient.draw(in: CGRect(x: 0, y: 0, width: W, height: H), angle: 0)
    NSGraphicsContext.restoreGraphicsState()

    // Positions are for left-to-right; `place` mirrors a rect for right-to-left.
    func place(_ r: CGRect) -> CGRect { rtl ? CGRect(x: W - r.maxX, y: r.minY, width: r.width, height: r.height) : r }

    // Icon and name.
    let iconRect = place(CGRect(x: 56, y: 64, width: 96, height: 96))
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: iconRect, xRadius: 22, yRadius: 22).addClip()
    icon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
              hints: [.interpolation: NSImageInterpolation.high.rawValue])
    NSGraphicsContext.restoreGraphicsState()
    let nameWidth: CGFloat = 400
    let name = text(Layout.brand, size: 36, weight: .bold, color: Palette.headline, rtl: rtl)
    if let subtitle {
        let sub = fitted(subtitle, size: 21, minimum: 15, weight: .medium, color: Palette.caption,
                         width: nameWidth, maxLines: 1, rtl: rtl)
        name.draw(with: place(CGRect(x: 168, y: 70, width: nameWidth, height: 46)),
                  options: [.usesLineFragmentOrigin, .usesFontLeading])
        sub.draw(with: place(CGRect(x: 168, y: 116, width: nameWidth, height: 34)),
                 options: [.usesLineFragmentOrigin, .usesFontLeading])
    } else {
        name.draw(with: place(CGRect(x: 168, y: 88, width: nameWidth, height: 46)),
                  options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    // Headline, accent bar and caption, bottom-aligned so short headlines sit low like the English one.
    let head = fitted(headline, size: 56, minimum: 34, weight: .heavy, color: Palette.headline,
                      width: Layout.textWidth, maxLines: 2, rtl: rtl)
    let headHeight = height(head, width: Layout.textWidth)
    let cap = fitted(caption, size: 23, minimum: 17, weight: .medium, color: Palette.caption,
                     width: Layout.textWidth - 40, maxLines: 2, rtl: rtl)
    let capHeight = height(cap, width: Layout.textWidth - 40)
    let bottom: CGFloat = H - 46
    let capTop = bottom - capHeight
    let barTop = capTop - 24 - 6
    let headTop = max(184, barTop - 30 - headHeight)
    head.draw(with: place(CGRect(x: Layout.edge, y: headTop, width: Layout.textWidth, height: headHeight)),
              options: [.usesLineFragmentOrigin, .usesFontLeading])
    Palette.accent.setFill()
    NSBezierPath(roundedRect: place(CGRect(x: 57, y: barTop, width: 80, height: 6)), xRadius: 3, yRadius: 3).fill()
    cap.draw(with: place(CGRect(x: 56, y: capTop, width: Layout.textWidth - 40, height: capHeight)),
             options: [.usesLineFragmentOrigin, .usesFontLeading])

    NSGraphicsContext.restoreGraphicsState()
    guard let image = cg.makeImage(),
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { fail("could not encode \(out.path)") }
    try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
    try png.write(to: out)
}

let args = CommandLine.arguments
guard args.count == 6 else {
    FileHandle.standardError.write(
        "usage: compose-play-feature-graphic.swift ART.png ICON.png METADATA_DIR CAPTIONS_DIR OUT_DIR\n".data(using: .utf8)!)
    exit(2)
}
guard let art = NSImage(contentsOfFile: args[1]), let icon = NSImage(contentsOfFile: args[2]) else {
    fail("cannot read the art or the icon")
}
// Use the art's pixel size, so the crop rectangle is in pixels.
if let rep = art.representations.first { art.size = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh) }
let metadata = URL(fileURLWithPath: args[3], isDirectory: true)
let captionsDir = URL(fileURLWithPath: args[4], isDirectory: true)
let outDir = URL(fileURLWithPath: args[5], isDirectory: true)
do {
    let files = try FileManager.default.contentsOfDirectory(at: captionsDir, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    for file in files {
        let captions = try JSONDecoder().decode(Captions.self, from: Data(contentsOf: file))
        guard let frame = captions.frames.first(where: { $0.id == "01-paycheck-check" }) else {
            fail("\(file.lastPathComponent) has no 01-paycheck-check frame")
        }
        let listing = try JSONDecoder().decode(
            Listing.self, from: Data(contentsOf: metadata.appendingPathComponent(captions.locale + ".json")))
        let prefix = Layout.brand + ": "
        let subtitle = listing.title.hasPrefix(prefix) ? String(listing.title.dropFirst(prefix.count)) : nil
        let rtl = ["ar", "he", "iw", "fa", "ur"].contains { captions.locale.hasPrefix($0) }
        try compose(art: art, icon: icon, headline: frame.headline, caption: frame.caption, subtitle: subtitle,
                    rtl: rtl, out: outDir.appendingPathComponent(captions.locale).appendingPathComponent("feature-graphic.png"))
        print(captions.locale)
    }
} catch {
    fail(error.localizedDescription)
}

// Regenerates the Control Center icons: swift Scripts/make-control-symbols.swift
//
// Controls can only show symbol images, so every "cup with a duration above it"
// icon is pre-built as a custom symbol: an outlined cup for off, a filled cup for on.
import AppKit
import CoreText

let catalog = URL(fileURLWithPath: "NonSleeperWidget/Assets.xcassets")

// MARK: - A tiny path model (SVG coordinates: y grows downwards)

enum Segment {
    case line(CGPoint)
    case curve(CGPoint, CGPoint, CGPoint)

    var end: CGPoint {
        switch self {
        case .line(let point), .curve(_, _, let point): point
        }
    }
}

struct Contour {
    var start: CGPoint
    var segments: [Segment] = []

    /// Shoelace area over the segment end points; only its sign and rough size matter.
    var signedArea: CGFloat {
        let points = [start] + segments.map(\.end)
        var area: CGFloat = 0
        for (index, point) in points.enumerated() {
            let next = points[(index + 1) % points.count]
            area += point.x * next.y - next.x * point.y
        }
        return area / 2
    }

    var reversed: Contour {
        var points = [start] + segments.map(\.end)
        var result = Contour(start: points.removeLast())
        for segment in segments.reversed() {
            let target = points.removeLast()
            switch segment {
            case .line: result.segments.append(.line(target))
            case .curve(let control1, let control2, _): result.segments.append(.curve(control2, control1, target))
            }
        }
        return result
    }

    /// Solid shapes and holes wind in opposite directions, so the result is
    /// the same under both the non-zero and the even-odd fill rule.
    func wound(positive: Bool) -> Contour {
        (signedArea > 0) == positive ? self : reversed
    }

    var svg: String {
        func format(_ point: CGPoint) -> String { String(format: "%.2f %.2f", point.x, point.y) }
        var parts = ["M\(format(start))"]
        for segment in segments {
            switch segment {
            case .line(let point): parts.append("L\(format(point))")
            case .curve(let control1, let control2, let point):
                parts.append("C\(format(control1)) \(format(control2)) \(format(point))")
            }
        }
        return parts.joined(separator: " ") + " Z"
    }
}

/// A rectangle with separate corner radii for its top and bottom edges.
func roundedRect(_ rect: CGRect, top: CGFloat, bottom: CGFloat) -> Contour {
    let k: CGFloat = 0.5523
    var contour = Contour(start: CGPoint(x: rect.minX + top, y: rect.minY))
    contour.segments = [
        .line(CGPoint(x: rect.maxX - top, y: rect.minY)),
        .curve(CGPoint(x: rect.maxX - top + top * k, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + top - top * k),
               CGPoint(x: rect.maxX, y: rect.minY + top)),
        .line(CGPoint(x: rect.maxX, y: rect.maxY - bottom)),
        .curve(CGPoint(x: rect.maxX, y: rect.maxY - bottom + bottom * k), CGPoint(x: rect.maxX - bottom + bottom * k, y: rect.maxY),
               CGPoint(x: rect.maxX - bottom, y: rect.maxY)),
        .line(CGPoint(x: rect.minX + bottom, y: rect.maxY)),
        .curve(CGPoint(x: rect.minX + bottom - bottom * k, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY - bottom + bottom * k),
               CGPoint(x: rect.minX, y: rect.maxY - bottom)),
        .line(CGPoint(x: rect.minX, y: rect.minY + top)),
        .curve(CGPoint(x: rect.minX, y: rect.minY + top - top * k), CGPoint(x: rect.minX + top - top * k, y: rect.minY),
               CGPoint(x: rect.minX + top, y: rect.minY)),
    ]
    return contour
}

/// The right half of a ring, as one closed band.
func handle(center: CGPoint, outer: CGFloat, inner: CGFloat) -> Contour {
    let k: CGFloat = 0.5523
    func arc(_ radius: CGFloat, from start: CGFloat, to end: CGFloat) -> [Segment] {
        // Two quarter turns through the rightmost point; `start`/`end` are -1 (top) or 1 (bottom).
        let right = CGPoint(x: center.x + radius, y: center.y)
        let first = CGPoint(x: center.x, y: center.y + start * radius)
        let last = CGPoint(x: center.x, y: center.y + end * radius)
        return [
            .curve(CGPoint(x: first.x + radius * k, y: first.y), CGPoint(x: right.x, y: right.y + start * radius * k), right),
            .curve(CGPoint(x: right.x, y: right.y + end * radius * k), CGPoint(x: last.x + radius * k, y: last.y), last),
        ]
    }
    var contour = Contour(start: CGPoint(x: center.x, y: center.y - outer))
    contour.segments = arc(outer, from: -1, to: 1)
        + [.line(CGPoint(x: center.x, y: center.y + inner))]
        + arc(inner, from: 1, to: -1)
    return contour
}

/// The glyph outlines of `text`, scaled to fit `box` and centred in it.
func textContours(_ text: String, in box: CGRect) -> [Contour] {
    let font = NSFont.systemFont(ofSize: 100, weight: .heavy, width: .condensed)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
    let path = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let attributes = CTRunGetAttributes(run) as NSDictionary
        let runFont = attributes[kCTFontAttributeName as String] as! CTFont
        let count = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRange(), &glyphs)
        CTRunGetPositions(run, CFRange(), &positions)
        for (glyph, position) in zip(glyphs, positions) {
            var transform = CGAffineTransform(translationX: position.x, y: position.y)
            if let glyphPath = CTFontCreatePathForGlyph(runFont, glyph, &transform) {
                path.addPath(glyphPath)
            }
        }
    }

    let bounds = path.boundingBoxOfPath
    let scale = min(box.width / bounds.width, box.height / bounds.height)
    // Flip y (fonts grow upwards) and centre in the box.
    func place(_ point: CGPoint) -> CGPoint {
        CGPoint(x: box.midX + (point.x - bounds.midX) * scale, y: box.midY - (point.y - bounds.midY) * scale)
    }

    var contours: [Contour] = []
    var current: Contour?
    var cursor = CGPoint.zero
    path.applyWithBlock { element in
        let points = element.pointee.points
        switch element.pointee.type {
        case .moveToPoint:
            if let current { contours.append(current) }
            current = Contour(start: place(points[0]))
            cursor = points[0]
        case .addLineToPoint:
            current?.segments.append(.line(place(points[0])))
            cursor = points[0]
        case .addQuadCurveToPoint:
            let control1 = CGPoint(x: cursor.x + (points[0].x - cursor.x) * 2 / 3, y: cursor.y + (points[0].y - cursor.y) * 2 / 3)
            let control2 = CGPoint(x: points[1].x + (points[0].x - points[1].x) * 2 / 3, y: points[1].y + (points[0].y - points[1].y) * 2 / 3)
            current?.segments.append(.curve(place(control1), place(control2), place(points[1])))
            cursor = points[1]
        case .addCurveToPoint:
            current?.segments.append(.curve(place(points[0]), place(points[1]), place(points[2])))
            cursor = points[2]
        case .closeSubpath:
            break
        @unknown default:
            break
        }
    }
    if let current { contours.append(current) }
    return contours
}

// MARK: - The cup

/// A closed shape from a start point and cubic curves / lines.
func shape(_ start: CGPoint, _ segments: Segment...) -> Contour {
    Contour(start: start, segments: segments)
}

func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

// The same cup and saucer as the app icon, with the duration above it.
let width: CGFloat = 108
let textBox = CGRect(x: 0, y: -94, width: width, height: 36)
let cup = shape(point(22, -50), .line(point(86, -50)),
                .curve(point(86, -20), point(74, -6), point(54, -6)),
                .curve(point(34, -6), point(22, -20), point(22, -50)))
let cupInside = shape(point(30, -42), .line(point(78, -42)),
                      .curve(point(78, -24), point(68, -14), point(54, -14)),
                      .curve(point(40, -14), point(30, -24), point(30, -42)))
let cupHandle = handle(center: point(84, -36), outer: 15, inner: 8)
let saucer = roundedRect(CGRect(x: 8, y: 0, width: 92, height: 10), top: 5, bottom: 5)

func symbol(text: String, filled: Bool) -> String {
    var glyphs = textContours(text, in: textBox)
    // Glyph outlines and their counters already wind in opposite directions;
    // flip all of them together so the outlines are solid like the cup.
    let outline = glyphs.max { abs($0.signedArea) < abs($1.signedArea) }!
    if outline.signedArea < 0 { glyphs = glyphs.map(\.reversed) }

    var contours = [cup, cupHandle, saucer].map { $0.wound(positive: true) }
    if !filled {
        contours.append(cupInside.wound(positive: false))
    }
    contours += glyphs
    let path = contours.map(\.svg).joined(separator: " ")

    let originX: CGFloat = 1400, baseline: CGFloat = 1126
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
     <g id="Notes">
      <rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>
      <text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.3.0</text>
     </g>
     <g id="Guides">
      <line id="Baseline-S" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="696" y2="696"/>
      <line id="Capline-S" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="625.54" y2="625.54"/>
      <line id="Baseline-L" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="1556" y2="1556"/>
      <line id="Capline-L" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="1485.54" y2="1485.54"/>
      <line id="Baseline-M" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="\(baseline)" y2="\(baseline)"/>
      <line id="Capline-M" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="\(baseline - 70.46)" y2="\(baseline - 70.46)"/>
      <line id="left-margin-Regular-M" style="fill:none;stroke:#00AEEF;stroke-width:0.5;opacity:1.0;" x1="\(originX)" x2="\(originX)" y1="1030" y2="1150"/>
      <line id="right-margin-Regular-M" style="fill:none;stroke:#00AEEF;stroke-width:0.5;opacity:1.0;" x1="\(originX + width)" x2="\(originX + width)" y1="1030" y2="1150"/>
     </g>
     <g id="Symbols">
      <g id="Regular-M" transform="matrix(1 0 0 1 \(originX) \(baseline))">
       <path d="\(path)"/>
      </g>
     </g>
    </svg>
    """
}

// MARK: - Output

/// Asset key → text above the cup. Keep in sync with `SessionDuration.controlSymbol`.
var badges: [(key: String, text: String)] = [("inf", "∞")]
badges += (1...24).map { ("\($0)h", "\($0)h") }
badges += stride(from: 5, through: 55, by: 5).map { ("\($0)m", "\($0)m") }
badges += (1...24).map { ("\($0)hplus", "\($0)h+") }

let fileManager = FileManager.default
try fileManager.createDirectory(at: catalog, withIntermediateDirectories: true)
try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#
    .write(to: catalog.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

for badge in badges {
    for filled in [false, true] {
        let name = "mug.\(badge.key)" + (filled ? ".fill" : "")
        let directory = catalog.appendingPathComponent("\(name).symbolset")
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try symbol(text: badge.text, filled: filled)
            .write(to: directory.appendingPathComponent("\(name).svg"), atomically: true, encoding: .utf8)
        try #"{ "info" : { "author" : "xcode", "version" : 1 }, "symbols" : [ { "filename" : "\#(name).svg", "idiom" : "universal" } ] }"#
            .write(to: directory.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    }
}
print("Wrote \(badges.count * 2) symbols")

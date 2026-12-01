// Prepares a screenshot for the guide: crops it to the simulator and the panel, numbers the steps
// and rewrites the labels that should not be published (the names of one's own devices).
//
//   swift scripts/annotate-shot.swift <capture.jpg> <out.jpg> ['<json>']
//
// json: {"badges": [[n, x, y] | [n, x, y, toX, toY]], "labels": [{"at": [x, y, w, h], "text": "…"}]}
// Coordinates are those of the capture, from its top left corner.
import AppKit

let arguments = CommandLine.arguments
guard arguments.count >= 3, let source = NSImage(contentsOfFile: arguments[1]),
      let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write("annotate-shot <capture> <out> [json]\n".data(using: .utf8)!); exit(1)
}
struct Label: Decodable { let at: [CGFloat]; let text: String }
struct Notes: Decodable { var badges: [[CGFloat]]?; var labels: [Label]? }
let notes = arguments.count > 3 ? (try? JSONDecoder().decode(Notes.self, from: Data(arguments[3].utf8))) ?? Notes() : Notes()

let width = cg.width, height = cg.height
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                              hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
let g = context.cgContext
g.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
// From here on, top left origin.
g.translateBy(x: 0, y: CGFloat(height)); g.scaleBy(x: 1, y: -1)
NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)

func color(_ x: Int, _ y: Int) -> NSColor { bitmap.colorAt(x: x, y: y) ?? .black }
func dark(_ x: Int, _ y: Int) -> Bool {
    let c = color(x, y); return c.redComponent + c.greenComponent + c.blueComponent < 0.75
}

for label in notes.labels ?? [] where label.at.count == 4 {
    let rect = CGRect(x: label.at[0], y: label.at[1], width: label.at[2], height: label.at[3])
    // The row's own colour, taken from its far end, where there is no text.
    color(Int(rect.maxX) - 2, Int(rect.midY)).setFill()
    g.fill(rect)
    let text = NSAttributedString(string: label.text, attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor(white: 0.92, alpha: 1)])
    text.draw(at: CGPoint(x: rect.minX + 2, y: rect.midY - text.size().height / 2))
}

let amber = NSColor(red: 1, green: 0.72, blue: 0.1, alpha: 1)
for badge in notes.badges ?? [] where badge.count >= 3 {
    let centre = CGPoint(x: badge[1], y: badge[2]), radius: CGFloat = 11
    if badge.count >= 5 {
        let target = CGPoint(x: badge[3], y: badge[4])
        g.setLineCap(.round)
        for (stroke, line) in [(NSColor(white: 0, alpha: 0.55), CGFloat(4)), (amber, CGFloat(2))] {
            g.setStrokeColor(stroke.cgColor); g.setLineWidth(line)
            g.move(to: centre); g.addLine(to: target); g.strokePath()
        }
        g.setFillColor(amber.cgColor)
        g.fillEllipse(in: CGRect(x: target.x - 3.5, y: target.y - 3.5, width: 7, height: 7))
    }
    let circle = CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -1), blur: 5, color: NSColor(white: 0, alpha: 0.6).cgColor)
    g.setFillColor(amber.cgColor); g.fillEllipse(in: circle)
    g.restoreGState()
    g.setStrokeColor(NSColor(white: 0, alpha: 0.35).cgColor); g.setLineWidth(1); g.strokeEllipse(in: circle)
    let number = NSAttributedString(string: "\(Int(badge[0]))", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor(white: 0.08, alpha: 1)])
    let size = number.size()
    number.draw(at: CGPoint(x: centre.x - size.width / 2, y: centre.y - size.height / 2))
}
context.flushGraphics()

// The panel ends where the desktop begins: the first dark column from the right, at the toolbar's height.
// (colorAt counts rows from the top.)
var right = width - 1
while right > width / 2, !dark(right, 64) { right -= 1 }
let crop = CGRect(x: 8, y: 36, width: min(width, right + 9) - 8, height: height - 36)
guard let cut = bitmap.cgImage?.cropping(to: crop) else { exit(1) }
let out = NSBitmapImageRep(cgImage: cut)
guard let data = out.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { exit(1) }
try data.write(to: URL(fileURLWithPath: arguments[2]))
print("\(arguments[2])  \(cut.width)x\(cut.height)")

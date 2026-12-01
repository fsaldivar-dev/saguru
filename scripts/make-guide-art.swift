// Writes the titles on the guide's illustrations.
//
//   swift scripts/make-guide-art.swift
//
// The illustrations in assets/guia/arte/ carry no text, so they can be used in any language. This draws each
// chapter's title on the empty left side, in Spanish (the language the guide is written in), and saves the
// result in assets/guia/ as a JPEG. Type is set here rather than generated, so every accent comes out right.
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let art = root.appendingPathComponent("assets/guia/arte"), out = root.appendingPathComponent("assets/guia")

let pages: [(file: String, kicker: String, title: String, line: String)] = [
    ("portada", "SAGURU", "Guía de usuario", "Todo lo que puedes hacer\ncon el Simulador de iOS"),
    ("proyectos", "CAPÍTULO 2", "Proyectos", "Lo que configuras es de la app,\ny solo se guarda si quieres"),
    ("mocks", "CAPÍTULO 3", "Red y mocks", "Una ruta, varias respuestas"),
    ("escenarios", "CAPÍTULO 3", "Escenarios", "Una situación completa,\na un clic"),
    ("compartir", "CAPÍTULO 2", "Compartir", "Se revisa lo que lleva\nantes de salir de tu Mac"),
    ("camara", "CAPÍTULO 4", "Cámara", "La que el simulador no tiene"),
]

func font(_ name: String, _ size: CGFloat, _ fallback: NSFont.Weight) -> NSFont {
    NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: fallback)
}

for page in pages {
    guard let source = NSImage(contentsOf: art.appendingPathComponent("\(page.file).jpg")),
          let pixels = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("falta \(page.file)"); continue }
    let width = pixels.width, height = pixels.height
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
    context.draw(pixels, in: CGRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

    // Sizes are for a picture 1600 wide.
    let scale = CGFloat(width) / 1600
    let left = 96 * scale
    func draw(_ text: String, _ font: NSFont, _ color: NSColor, top: CGFloat, tracking: CGFloat = 0, leading: CGFloat = 1) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = leading
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: tracking, .paragraphStyle: style])
        let box = string.boundingRect(with: CGSize(width: 620 * scale, height: 2000), options: [.usesLineFragmentOrigin])
        string.draw(with: CGRect(x: left, y: CGFloat(height) - top - box.height, width: 620 * scale, height: box.height), options: [.usesLineFragmentOrigin])
        return top + box.height
    }
    let lines = CGFloat(page.line.components(separatedBy: "\n").count)
    var y = (CGFloat(height) - (150 + 44 * lines) * scale) / 2
    y = draw(page.kicker, font("AvenirNext-DemiBold", 22 * scale, .semibold), NSColor(srgbRed: 0.36, green: 0.72, blue: 1, alpha: 1), top: y, tracking: 3 * scale) + 10 * scale
    y = draw(page.title, font("AvenirNext-Bold", 78 * scale, .bold), .white, top: y, leading: 0.95) + 12 * scale
    _ = draw(page.line, font("AvenirNext-Medium", 30 * scale, .medium), NSColor(white: 0.78, alpha: 1), top: y, leading: 1.12)

    guard let image = context.makeImage() else { continue }
    let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.86])
    try? jpeg?.write(to: out.appendingPathComponent("\(page.file).jpg"))
    print("\(page.file).jpg", width, "×", height)
}

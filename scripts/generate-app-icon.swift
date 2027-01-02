import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draw one vector design at each of macOS's standard iconset resolutions.
// The rainbow accent uses the same sRGB values as NoteRainbow.
private let rainbow: [UInt32] = [
  0xF04455, 0xFF882E, 0xFFDB42, 0x55D56B, 0x28D9ED, 0x3158D9, 0x9935C9,
]
private let space = CGColorSpace(name: CGColorSpace.sRGB)!

private func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
  CGColor(colorSpace: space, components: [
    CGFloat((hex >> 16) & 255) / 255,
    CGFloat((hex >> 8) & 255) / 255,
    CGFloat(hex & 255) / 255,
    alpha,
  ])!
}

private func rounded(_ rect: CGRect, radius: CGFloat) -> CGPath {
  CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

private func fill(_ path: CGPath, _ hex: UInt32, in context: CGContext, alpha: CGFloat = 1) {
  context.addPath(path)
  context.setFillColor(color(hex, alpha: alpha))
  context.fillPath()
}

private func gradient(_ path: CGPath, from startColor: UInt32, to endColor: UInt32,
                      start: CGPoint, end: CGPoint, in context: CGContext) {
  context.saveGState()
  context.addPath(path)
  context.clip()
  let colors = [color(startColor), color(endColor)] as CFArray
  if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
    context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  }
  context.restoreGState()
}

private func drawIcon(_ context: CGContext) {
  // Transparent outside the rounded tile, with a generous macOS icon margin.
  let tile = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 184)
  gradient(tile, from: 0x414D69, to: 0x232C40,
    start: CGPoint(x: 180, y: 100), end: CGPoint(x: 840, y: 924), in: context)

  // Two slightly offset paper layers suggest a board of independent notes.
  let rearNote = rounded(CGRect(x: 232, y: 216, width: 558, height: 535), radius: 40)
  context.saveGState()
  context.translateBy(x: 512, y: 484)
  context.rotate(by: -0.09)
  context.translateBy(x: -512, y: -484)
  fill(rearNote, 0x9935C9, in: context)
  context.restoreGState()
  let middleNote = rounded(CGRect(x: 240, y: 225, width: 575, height: 546), radius: 40)
  context.saveGState()
  context.translateBy(x: 526, y: 500)
  context.rotate(by: 0.06)
  context.translateBy(x: -526, y: -500)
  fill(middleNote, 0x28D9ED, in: context)
  context.restoreGState()

  // The yellow foreground sticky note has a turned-up corner.
  let paper = CGMutablePath()
  paper.move(to: CGPoint(x: 265, y: 245))
  paper.addLine(to: CGPoint(x: 745, y: 245))
  paper.addQuadCurve(to: CGPoint(x: 785, y: 285), control: CGPoint(x: 785, y: 245))
  paper.addLine(to: CGPoint(x: 785, y: 630))
  paper.addLine(to: CGPoint(x: 655, y: 760))
  paper.addLine(to: CGPoint(x: 265, y: 760))
  paper.addQuadCurve(to: CGPoint(x: 225, y: 720), control: CGPoint(x: 225, y: 760))
  paper.addLine(to: CGPoint(x: 225, y: 285))
  paper.addQuadCurve(to: CGPoint(x: 265, y: 245), control: CGPoint(x: 225, y: 245))
  paper.closeSubpath()

  context.saveGState()
  context.setShadow(offset: CGSize(width: 0, height: 14), blur: 25, color: color(0x101525, alpha: 0.44))
  fill(paper, 0xFFDB42, in: context)
  context.restoreGState()
  gradient(paper, from: 0xFFE66D, to: 0xFFDB42,
    start: CGPoint(x: 225, y: 245), end: CGPoint(x: 785, y: 760), in: context)

  // A single rainbow underline retains the app's full note-color palette,
  // even though the main note is deliberately a familiar sticky yellow.
  let ribbon = rounded(CGRect(x: 278, y: 302, width: 454, height: 46), radius: 23)
  context.saveGState()
  context.addPath(ribbon)
  context.clip()
  for (index, hex) in rainbow.enumerated() {
    let left = 278 + 454 * CGFloat(index) / CGFloat(rainbow.count)
    let right = 278 + 454 * CGFloat(index + 1) / CGFloat(rainbow.count)
    context.setFillColor(color(hex))
    context.fill(CGRect(x: left, y: 302, width: right - left + 0.5, height: 46))
  }
  context.restoreGState()

  // Large, simple Markdown-like strokes remain recognizable at Dock sizes.
  let ink: UInt32 = 0x343B51
  fill(rounded(CGRect(x: 282, y: 403, width: 405, height: 30), radius: 15), ink, in: context)
  fill(rounded(CGRect(x: 282, y: 476, width: 338, height: 30), radius: 15), ink, in: context, alpha: 0.83)
  fill(rounded(CGRect(x: 282, y: 549, width: 270, height: 30), radius: 15), ink, in: context, alpha: 0.67)

  let fold = CGMutablePath()
  fold.move(to: CGPoint(x: 655, y: 760))
  fold.addLine(to: CGPoint(x: 655, y: 660))
  fold.addQuadCurve(to: CGPoint(x: 685, y: 630), control: CGPoint(x: 655, y: 630))
  fold.addLine(to: CGPoint(x: 785, y: 630))
  fold.closeSubpath()
  gradient(fold, from: 0xE0AA24, to: 0xFFF0A0,
    start: CGPoint(x: 655, y: 630), end: CGPoint(x: 756, y: 729), in: context)
}

private func writeIcon(size: Int, to url: URL) throws {
  guard let context = CGContext(data: nil, width: size, height: size,
      bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    throw CocoaError(.fileWriteUnknown)
  }
  context.clear(CGRect(x: 0, y: 0, width: size, height: size))
  context.translateBy(x: 0, y: CGFloat(size))
  context.scaleBy(x: CGFloat(size) / 1024, y: -CGFloat(size) / 1024)
  drawIcon(context)

  guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    throw CocoaError(.fileWriteUnknown)
  }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else {
    throw CocoaError(.fileWriteUnknown)
  }
}

guard CommandLine.arguments.count == 2 else {
  fputs("Usage: generate-app-icon.swift <output.iconset>\n", stderr)
  exit(2)
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
  try writeIcon(size: size, to: directory.appendingPathComponent("icon_\(size)x\(size).png"))
  try writeIcon(size: size * 2, to: directory.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}

// Draws the CopyPad app icon (1024×1024 PNG) with CoreGraphics:
// a macOS-style rounded tile with a brick-red gradient and a white note
// sheet showing a terminal prompt ">_".
//
//     swiftc scripts/make-app-icon.swift -o /tmp/make-app-icon
//     /tmp/make-app-icon icon_1024.png
//
// Then scripts/build-app-icon.sh turns the PNG into the asset catalog sizes.
//
// Everything is authored in a 200×200, y-down design space (like SVG) and
// mapped onto the tile.

import AppKit
import CoreGraphics

let canvas: CGFloat = 1024
let inset: CGFloat = 100 // standard breathing room around a macOS icon
let body = canvas - 2 * inset

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
               colors: colors as CFArray, locations: nil)!
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(canvas), height: Int(canvas), bitsPerComponent: 8,
                    bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// Design space: 0...200, y down.
ctx.translateBy(x: inset, y: canvas - inset)
ctx.scaleBy(x: body / 200, y: -body / 200)

// Tile: squircle-like rounded square with a vertical gradient.
let tile = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 200, height: 200),
                  cornerWidth: 46, cornerHeight: 46, transform: nil)
ctx.saveGState()
ctx.addPath(tile)
ctx.clip()
ctx.drawLinearGradient(gradient([rgb(0xD2684C), rgb(0xB5513A)]),
                       start: CGPoint(x: 100, y: 0), end: CGPoint(x: 100, y: 200), options: [])
// Top sheen: the glassy highlight over the upper half.
ctx.drawLinearGradient(gradient([CGColor(gray: 1, alpha: 0.15), CGColor(gray: 1, alpha: 0)]),
                       start: CGPoint(x: 100, y: 0), end: CGPoint(x: 100, y: 100), options: [])
ctx.restoreGState()

// Note sheet: white with a faint warm gradient and a soft shadow.
let sheetRect = CGRect(x: 48, y: 36, width: 104, height: 128)
let sheet = CGPath(roundedRect: sheetRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 5), blur: 9, color: rgb(0x46180D, 0.40))
ctx.addPath(sheet)
ctx.setFillColor(CGColor(gray: 1, alpha: 1))
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(sheet)
ctx.clip()
ctx.drawLinearGradient(gradient([rgb(0xFFFFFF), rgb(0xF8E8E2)]),
                       start: CGPoint(x: 100, y: sheetRect.minY),
                       end: CGPoint(x: 100, y: sheetRect.maxY), options: [])
ctx.restoreGState()

// Strokes on the sheet: round caps and joins keep them plump.
func stroke(_ points: [CGPoint], width: CGFloat, color: CGColor) {
    let path = CGMutablePath()
    path.addLines(between: points)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(color)
    ctx.strokePath()
    ctx.restoreGState()
}

let ink = rgb(0xB4472E)
// ">" prompt and "_" cursor.
stroke([CGPoint(x: 68, y: 66), CGPoint(x: 92, y: 86), CGPoint(x: 68, y: 106)], width: 12, color: ink)
stroke([CGPoint(x: 102, y: 106), CGPoint(x: 132, y: 106)], width: 12, color: ink)
// Two faint lines of notes below the prompt.
stroke([CGPoint(x: 68, y: 128), CGPoint(x: 132, y: 128)], width: 6, color: rgb(0xB4472E, 0.28))
stroke([CGPoint(x: 68, y: 144), CGPoint(x: 112, y: 144)], width: 6, color: rgb(0xB4472E, 0.28))

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("wrote \(output)")

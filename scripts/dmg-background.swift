// Music Spotlight: a Spotlight-style music panel for the macOS menu bar.
// Copyright (C) 2026 Joshua Tyree
//
// This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation, either version 3 of the License, or (at your
// option) any later version.
//
// This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License
// for more details.
//
// You should have received a copy of the GNU General Public License along with this program. If not, see
// <https://www.gnu.org/licenses/>.

// Draws the background of the disk image window: an arrow from the app to Applications and a short hint.
// Usage: swift scripts/dmg-background.swift <output.png> <scale>
// package.sh calls this. The layout must match the icon positions set there.
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let scale = Double(args[2]) else {
    fatalError("Usage: dmg-background.swift <output.png> <scale>")
}
let size = NSSize(width: 600, height: 400)

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSGradient(
    starting: NSColor(srgbRed: 0.97, green: 0.98, blue: 1.0, alpha: 1),
    ending: NSColor(srgbRed: 0.90, green: 0.92, blue: 0.97, alpha: 1)
)!.draw(in: NSRect(origin: .zero, size: size), angle: -90)

// Arrow between the two icons. AppKit's origin is bottom left; Finder's icon positions are from the top left.
let arrowColor = NSColor(srgbRed: 0.45, green: 0.50, blue: 0.62, alpha: 1)
arrowColor.setStroke()
arrowColor.setFill()
let y = size.height - 190
let shaft = NSBezierPath()
shaft.move(to: NSPoint(x: 245, y: y))
shaft.line(to: NSPoint(x: 340, y: y))
shaft.lineWidth = 6
shaft.lineCapStyle = .round
shaft.stroke()
let head = NSBezierPath()
head.move(to: NSPoint(x: 360, y: y))
head.line(to: NSPoint(x: 335, y: y + 16))
head.line(to: NSPoint(x: 335, y: y - 16))
head.close()
head.fill()

let caption = "Drag Music Spotlight to Applications to install"
let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 14, weight: .medium),
    .foregroundColor: NSColor(srgbRed: 0.30, green: 0.34, blue: 0.44, alpha: 1),
]
let textSize = caption.size(withAttributes: attributes)
caption.draw(at: NSPoint(x: (size.width - textSize.width) / 2, y: 60), withAttributes: attributes)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("Couldn't encode PNG") }
try png.write(to: URL(fileURLWithPath: args[1]))

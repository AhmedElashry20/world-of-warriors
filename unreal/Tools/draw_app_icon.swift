// The program's icon on a Mac, from the game's own (assets/store/icon_1024.png), in the shape and with
// the margin Apple's icons have. Unreal takes it from Build/Mac/Resources when it packs the game.
// Usage: swift Tools/draw_app_icon.swift        (from the unreal/ folder)
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let from = URL(fileURLWithPath: "../assets/store/icon_1024.png")
let set = URL(fileURLWithPath: "Build/Mac/Resources/Assets.xcassets")
let into = set.appendingPathComponent("AppIcon.appiconset")
guard let source = CGImageSourceCreateWithURL(from as CFURL, nil), let art = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
	fatalError("No picture at \(from.path)")
}
try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)

func draw(_ side: Int, _ name: String) {
	let to = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
		space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
	to.interpolationQuality = .high
	// Apple's grid: a plate of 824 with corners of 185 in a square of 1024.
	let unit = CGFloat(side) / 1024
	let plate = CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
	let shape = CGPath(roundedRect: plate, cornerWidth: 185 * unit, cornerHeight: 185 * unit, transform: nil)
	to.saveGState()
	to.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 20 * unit, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
	to.addPath(shape)
	to.setFillColor(CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1))
	to.fillPath()
	to.restoreGState()
	to.addPath(shape)
	to.clip()
	to.draw(art, in: plate)
	let out = CGImageDestinationCreateWithURL(into.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
	CGImageDestinationAddImage(out, to.makeImage()!, nil)
	guard CGImageDestinationFinalize(out) else { fatalError("Did not write \(name)") }
}

var images: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
	for scale in [1, 2] {
		let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
		draw(size * scale, name)
		images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
	}
}
let info: [String: Any] = ["author": "xcode", "version": 1]
for (folder, what) in [(into, ["images": images, "info": info] as [String: Any]), (set, ["info": info])] {
	try JSONSerialization.data(withJSONObject: what, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent("Contents.json"))
}

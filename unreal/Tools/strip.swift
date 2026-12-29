// Joins pictures of one motion into one, to judge the motion by: every <prefix><name>_<n>.png of a
// folder, in order, four a row, into <out>/<name>.jpg. Tools/moves.sh uses it.
//   swift unreal/Tools/strip.swift <folder> <out folder> <prefix> [width of one, default 640]
import AppKit

let args = CommandLine.arguments
let folder = args[1], out = args[2], prefix = args[3]
let wide = args.count > 4 ? Int(args[4])! : 640
var motions: [String: [(Int, String)]] = [:]
for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where file.hasPrefix(prefix) && file.hasSuffix(".png") {
	let name = file.dropFirst(prefix.count).dropLast(4)
	if let cut = name.lastIndex(of: "_"), let n = Int(name[name.index(after: cut)...]) {
		motions[String(name[..<cut]), default: []].append((n, folder + "/" + file))
	}
}
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (name, shots) in motions.sorted(by: { $0.key < $1.key }) {
	let frames = shots.sorted { $0.0 < $1.0 }.compactMap { NSImage(contentsOfFile: $0.1) }
	guard let first = frames.first else { continue }
	let high = Int(Double(wide) * Double(first.size.height / first.size.width))
	let rows = (frames.count + 3) / 4
	let sheet = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide * min(4, frames.count), pixelsHigh: high * rows, bitsPerSample: 8,
		samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
	NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
	for (i, frame) in frames.enumerated() {
		frame.draw(in: NSRect(x: i % 4 * wide, y: (rows - 1 - i / 4) * high, width: wide, height: high))
	}
	let path = out + "/" + name + ".jpg"
	try! sheet.representation(using: .jpeg, properties: [.compressionFactor: 0.88])!.write(to: URL(fileURLWithPath: path))
	print("\(path): \(frames.count) moments")
}

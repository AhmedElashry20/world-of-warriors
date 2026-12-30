// Draws the streets' printed sheet: shop boards, posters, painted advertisements, street plates, price cards,
// house numbers, labels, banners. macOS sets the Arabic letters (CoreText); the fonts are the game's own.
// Every shop, brand and film here is made up; the streets' names are the streets' own.
// Beside it, half as large, the sheet of its form (Shaders/WowStreets.ush, WowStreetPrint): red, how far a thing stands
// out; green, how brightly it is lit from within; blue, how much of it is painted iron, that rusts.
// What a board or a bill shows is a photograph (streets/photos; whose each is: SOURCES.csv beside them), never a drawing.
// Usage: swift print_sheet.swift <folder of the game's fonts> <folder of the sign writers' fonts> <folder of the photographs> <print.png> <form.png>
import CoreGraphics
import CoreText
import Foundation
import ImageIO

let args = CommandLine.arguments
let side = 4096.0
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func sheet(_ n: Double) -> CGContext {
	let c = CGContext(data: nil, width: Int(n), height: Int(n), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
	c.translateBy(x: 0, y: n)
	c.scaleBy(x: n / side, y: -n / side)      // from the top left down, as the sheet's numbers go
	c.setShouldAntialias(true)
	return c
}
let print_ = sheet(side), form_ = sheet(side / 2)
var g = print_                                // (what is being drawn on)
var dice: UInt64 = 20261229
func rnd() -> Double { dice = dice &* 6364136223846793005 &+ 1442695040888963407; return Double((dice >> 33) & 0xffffff) / Double(0x1000000) }
func rnd(_ a: Double, _ b: Double) -> Double { a + (b - a) * rnd() }

for f in ["IBMPlexSansArabic-Bold.ttf", "IBMPlexSansArabic-Regular.ttf"] {
	CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: args[1] + "/" + f) as CFURL, .process, nil)
}
/// The hands the city's signs are written in: ruq'a and nastaliq of the brush, naskh for gilt, kufi, and the printer's fat ones.
enum Hand: String { case plex = "", ruqaa = "ArefRuqaa-Bold.ttf", gulzar = "Gulzar-Regular.ttf", amiri = "Amiri-Bold.ttf", kufi = "ReemKufi.ttf", lalezar = "Lalezar-Regular.ttf", rakkas = "Rakkas-Regular.ttf", katibeh = "Katibeh-Regular.ttf", jomhuria = "Jomhuria-Regular.ttf" }
var hands: [String: CTFontDescriptor] = [:]
func font(_ h: Hand, _ size: Double, _ bold: Bool) -> CTFont {
	if h == .plex { return CTFontCreateWithName((bold ? "IBMPlexSansArabic-Bold" : "IBMPlexSansArabic-Regular") as CFString, size, nil) }
	if hands[h.rawValue] == nil {
		guard let d = (CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: args[2] + "/" + h.rawValue) as CFURL) as? [CTFontDescriptor])?.first else { fatalError("no font \(h.rawValue)") }
		hands[h.rawValue] = h == .kufi ? CTFontDescriptorCreateCopyWithVariation(d, 0x77676874 as CFNumber, 700) : d
	}
	return CTFontCreateWithFontDescriptor(hands[h.rawValue]!, size, nil)
}
func col(_ hex: String, _ a: Double = 1) -> CGColor {
	let v = UInt32(hex, radix: 16)!
	return CGColor(srgbRed: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255, alpha: a)
}
typealias R = CGRect
func fill(_ r: R, _ c: String, _ a: Double = 1) { g.setFillColor(col(c, a)); g.fill(r) }
func round(_ r: R, _ q: Double, _ c: String) { g.setFillColor(col(c)); g.addPath(CGPath(roundedRect: r, cornerWidth: q, cornerHeight: q, transform: nil)); g.fillPath() }
func frame(_ r: R, _ w: Double, _ c: String, _ q: Double = 0) {
	g.setStrokeColor(col(c)); g.setLineWidth(w)
	g.addPath(q > 0 ? CGPath(roundedRect: r, cornerWidth: q, cornerHeight: q, transform: nil) : CGPath(rect: r, transform: nil)); g.strokePath()
}
func dot(_ x: Double, _ y: Double, _ r: Double, _ c: String, _ a: Double = 1) { g.setFillColor(col(c, a)); g.fillEllipse(in: R(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
func shape(_ p: [(Double, Double)], _ c: String) {
	g.setFillColor(col(c)); g.beginPath(); g.move(to: CGPoint(x: p[0].0, y: p[0].1)); for q in p.dropFirst() { g.addLine(to: CGPoint(x: q.0, y: q.1)) }; g.closePath(); g.fillPath()
}
func stroke(_ p: [(Double, Double)], _ w: Double, _ c: String) {
	g.setStrokeColor(col(c)); g.setLineWidth(w); g.setLineCap(.round); g.setLineJoin(.round); g.beginPath(); g.move(to: CGPoint(x: p[0].0, y: p[0].1))
	for q in p.dropFirst() { g.addLine(to: CGPoint(x: q.0, y: q.1)) }; g.strokePath()
}
/// Words in the middle of `r`, as large as fit it. `deep`: painted as if they stood out, that far (a share of their size).
func say(_ s: String, _ r: R, _ c: String, bold: Bool = true, shadow: String? = nil, hand: Hand = .plex, deep: Double = 0.05, rim: (String, Double)? = nil, gilt: String? = nil) {
	func made(_ size: Double, _ c: String, _ thick: Double = 0) -> CTLine {
		var a: [CFString: Any] = [kCTFontAttributeName: font(hand, size, bold), kCTForegroundColorAttributeName: col(c)]
		if thick > 0 { a[kCTStrokeWidthAttributeName] = thick; a[kCTStrokeColorAttributeName] = col(c) }
		return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, a as CFDictionary)!)
	}
	let b = CTLineGetBoundsWithOptions(made(100, c), .useGlyphPathBounds)
	let size = 100 * min(r.width / max(1, b.width), r.height / max(1, b.height)), k = size / 100
	func put(_ l: CTLine, _ d: Double, _ e: Double, clip: Bool = false) {
		g.translateBy(x: r.midX - b.midX * k + d, y: r.midY + b.midY * k + e)
		g.scaleBy(x: 1, y: -1)
		g.textMatrix = .identity
		g.textPosition = .zero
		g.setTextDrawingMode(clip ? .clip : .fill)
		CTLineDraw(l, g)
	}
	func once(_ l: CTLine, _ d: Double, _ e: Double) { g.saveGState(); put(l, d, e); g.restoreGState() }
	if let shadow = shadow { let far = size * deep, n = max(1, Int(far / 1.5)); for i in stride(from: n, through: 1, by: -1) { let q = far * Double(i) / Double(n); once(made(size, shadow), q, q) } }
	if let rim = rim { for i in 0 ..< 20 { let a = Double(i) * .pi / 10; once(made(size, rim.0), rim.1 * cos(a), rim.1 * sin(a)) } }
	once(made(size, c), 0, 0)
	if let gilt = gilt {
		// Bright above, its own colour in the middle, dark below: as leaf on a rounded letter.
		g.saveGState(); put(made(size, c), 0, 0, clip: true)
		let l = CGGradient(colorsSpace: space, colors: [col(gilt), col(c), col(c), col("5a3a10", 0.9)] as CFArray, locations: [0, 0.4, 0.62, 1])!
		g.drawLinearGradient(l, start: CGPoint(x: 0, y: b.maxY * k), end: CGPoint(x: 0, y: b.minY * k), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); g.restoreGState()
	}
}
func melt(_ r: R, _ a: String, _ b: String, _ across: Bool = false) {
	let l = CGGradient(colorsSpace: space, colors: [col(a), col(b)] as CFArray, locations: [0, 1])!
	g.saveGState(); g.clip(to: r); g.drawLinearGradient(l, start: CGPoint(x: r.minX, y: r.minY), end: across ? CGPoint(x: r.maxX, y: r.minY) : CGPoint(x: r.minX, y: r.maxY), options: []); g.restoreGState()
}
/// `a` with that share of `b` in it.
func blend(_ a: String, _ b: String, _ t: Double) -> String {
	let x = UInt32(a, radix: 16)!, y = UInt32(b, radix: 16)!
	return [16, 8, 0].map { s in String(format: "%02x", Int((Double((x >> UInt32(s)) & 255) * (1 - t) + Double((y >> UInt32(s)) & 255) * t).rounded())) }.joined()
}
func cells(_ y0: Double, _ y1: Double, _ across: Int, _ down: Int, _ x0: Double = 0, _ x1: Double = 1) -> [R] {
	let w = (x1 - x0) * side / Double(across), h = (y1 - y0) * side / Double(down)
	return (0 ..< across * down).map { R(x: x0 * side + Double($0 % across) * w, y: y0 * side + Double($0 / across) * h, width: w, height: h) }
}
/// Everything drawn in `r` alone, in its own axes.
func inside(_ r: R, _ draw: (Double, Double) -> Void) { g.saveGState(); g.clip(to: r); g.translateBy(x: r.minX, y: r.minY); draw(r.width, r.height); g.restoreGState() }

fill(R(x: 0, y: 0, width: side, height: side), "c8c0b0")
g = form_; fill(R(x: 0, y: 0, width: side, height: side), "000000"); g = print_

// ---- Photographs for the boards and the bills
var album: [String: CGImage] = [:]
func shot(_ name: String) -> CGImage {
	if let i = album[name] { return i }
	guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: name.hasPrefix("../") ? args[1] + "/" + name : args[3] + "/" + name + ".jpg") as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { fatalError("no photograph \(name)") }
	album[name] = i
	return i
}
/// Grey, from nothing at `a` to all of it at `b` (shares of the length); for a photograph's edge that melts into its board.
func ramp(_ a: Double, _ b: Double, down: Bool = false) -> CGImage {
	let n = 256, c = CGContext(data: nil, width: down ? 1 : n, height: down ? n : 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
	for k in 0 ..< n { let t = min(1, max(0, (Double(k) / Double(n - 1) - a) / (b - a))); c.setFillColor(gray: t * t * (3 - 2 * t), alpha: 1); c.fill(down ? R(x: 0, y: Double(n - 1 - k), width: 1, height: 1) : R(x: Double(k), y: 0, width: 1, height: 1)) }
	return c.makeImage()!
}
/// The photograph over all of `r`. `at`: which part stays when it is longer than that; `zoom`: nearer; `edge`: where it melts away.
func photo(_ name: String, _ r: R, at: (Double, Double) = (0.5, 0.5), zoom: Double = 1, edge: CGImage? = nil, alpha: Double = 1) { lay(shot(name), r, at, zoom, edge, alpha) }
func lay(_ i: CGImage, _ r: R, _ at: (Double, Double), _ zoom: Double, _ edge: CGImage?, _ alpha: Double) {
	let k = max(r.width / Double(i.width), r.height / Double(i.height)) * zoom, w = Double(i.width) * k, h = Double(i.height) * k
	g.saveGState(); g.clip(to: r)
	g.translateBy(x: 0, y: r.minY + r.maxY); g.scaleBy(x: 1, y: -1)          // (its top is up)
	if let edge = edge { g.clip(to: r, mask: edge) }
	g.setAlpha(alpha); g.interpolationQuality = .high
	g.draw(i, in: R(x: r.minX - (w - r.width) * at.0, y: r.minY - (h - r.height) * (1 - at.1), width: w, height: h))
	g.restoreGState()
}
/// How bright each point of the photograph is, `n` points wide, from the top down.
func greys(_ name: String, _ n: Int) -> (Int, Int, [Double]) {
	let i = shot(name), m = max(1, n * i.height / i.width)
	var raw = [UInt8](repeating: 0, count: n * m)
	let c = CGContext(data: &raw, width: n, height: m, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
	c.interpolationQuality = .high; c.draw(i, in: R(x: 0, y: 0, width: n, height: m))
	let l = raw.sorted(), lo = Double(l[l.count / 50]), hi = Double(l[l.count - 1 - l.count / 50])
	return (n, m, raw.map { min(1, max(0, (Double($0) - lo) / max(1, hi - lo))) })
}
/// The photograph in the inks given, dark to light, one melting into the next: a two-ink print, a newspaper (`soft`: of how few points).
func inked(_ name: String, _ inks: [String], flat: Bool, soft: Int = 900, out: Int = 900) -> CGImage {
	let (n, m, l) = greys(name, soft), w = out, h = max(1, out * m / n)
	let c = inks.map { v -> [Double] in let x = UInt32(v, radix: 16)!; return [16, 8, 0].map { Double((x >> UInt32($0)) & 255) } }
	var raw = [UInt8](repeating: 255, count: w * h * 4)
	for y in 0 ..< h { for x in 0 ..< w {
		let u = max(0, min(Double(n) - 1.001, (Double(x) + 0.5) * Double(n) / Double(w) - 0.5)), v = max(0, min(Double(m) - 1.001, (Double(y) + 0.5) * Double(m) / Double(h) - 0.5))
		let a = Int(u), b = Int(v), p = u - Double(a), q = v - Double(b), a1 = min(n - 1, a + 1), b1 = min(m - 1, b + 1)
		let t = (l[b * n + a] * (1 - p) + l[b * n + a1] * p) * (1 - q) + (l[b1 * n + a] * (1 - p) + l[b1 * n + a1] * p) * q
		let s = flat ? min(Double(c.count) - 1, t * Double(c.count)) : t * (Double(c.count) - 1), k = min(c.count - 1, Int(s)), k1 = min(c.count - 1, k + 1)
		let f = flat ? max(0, min(1, (s - Double(k) - 0.93) / 0.07)) : s - Double(k)
		for e in 0 ..< 3 { raw[(y * w + x) * 4 + e] = UInt8(c[k][e] * (1 - f) + c[k1][e] * f) }
	} }
	return CGContext(data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
}
/// The photograph as a wall painter puts it on: `n` pots of colour, those the photograph has most of, each laid flat.
func painted(_ name: String, _ n: Int, soft: Int = 150, out: Int = 900) -> CGImage {
	func pixels(_ i: CGImage, _ w: Int, _ h: Int) -> [Double] {
		var raw = [UInt8](repeating: 0, count: w * h * 4)
		let c = CGContext(data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
		c.interpolationQuality = .high; c.draw(i, in: R(x: 0, y: 0, width: w, height: h)); return raw.map { Double($0) }
	}
	let i = shot(name), w = soft, h = max(1, soft * i.height / i.width), v = pixels(i, w, h)
	func far(_ p: (Double, Double, Double), _ q: (Double, Double, Double)) -> Double { let a = p.0 - q.0, b = p.1 - q.1, c = p.2 - q.2; return 0.3 * a * a + 0.5 * b * b + 0.2 * c * c + 0.35 * ((a - b) * (a - b) + (b - c) * (b - c)) }
	let all = (0 ..< w * h).map { (v[$0 * 4], v[$0 * 4 + 1], v[$0 * 4 + 2]) }
	var pots = [all[all.count / 2]]
	while pots.count < n { pots.append(stride(from: 0, to: all.count, by: 7).map { all[$0] }.max { a, b in pots.map { far(a, $0) }.min()! < pots.map { far(b, $0) }.min()! }!) }
	for _ in 0 ..< 14 {
		var sum = [(Double, Double, Double, Double)](repeating: (0, 0, 0, 0), count: n)
		for p in all { let k = (0 ..< n).min { far(p, pots[$0]) < far(p, pots[$1]) }!; sum[k].0 += p.0; sum[k].1 += p.1; sum[k].2 += p.2; sum[k].3 += 1 }
		for k in 0 ..< n where sum[k].3 > 0 { pots[k] = (sum[k].0 / sum[k].3, sum[k].1 / sum[k].3, sum[k].2 / sum[k].3) }
	}
	let W = out, H = max(1, out * h / w), big = pixels(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue).flatMap { _ in
		var raw = v.map { UInt8($0) }; return CGContext(data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage() }!, W, H)
	var raw = [UInt8](repeating: 255, count: W * H * 4)
	for k in 0 ..< W * H {
		let p = (big[k * 4], big[k * 4 + 1], big[k * 4 + 2]), o = (0 ..< n).map { ($0, far(p, pots[$0])) }.sorted { $0.1 < $1.1 }
		let f = 0.5 * max(0, 1 - (o[1].1 - o[0].1) / 60), a = pots[o[0].0], b = pots[o[1].0]          // (their edges a little blurred)
		raw[k * 4] = UInt8(a.0 * (1 - f) + b.0 * f); raw[k * 4 + 1] = UInt8(a.1 * (1 - f) + b.1 * f); raw[k * 4 + 2] = UInt8(a.2 * (1 - f) + b.2 * f)
	}
	return CGContext(data: &raw, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
}
/// A scanned surface pressed through what is painted in `r`: its light and dark, and where the paint has gone (`bare`) itself.
let planks = "../textures/weathered_brown_planks/weathered_brown_planks_diff_2k.jpg", metal = "../textures/rusty_metal_02/rusty_metal_02_diff_2k.jpg"
var pressed: [String: (CGImage, CGImage)] = [:]
func press(_ name: String, _ r: R, _ at: (Double, Double), flat: Double, strength: Double, bare: Double) {
	if pressed[name] == nil {
		let (n, m, l) = greys(name, 2048), mean = l.reduce(0, +) / Double(l.count)
		func grey(_ f: (Double) -> Double) -> CGImage { var raw = l.map { UInt8(max(0, min(1, f($0))) * 255) }; return CGContext(data: &raw, width: n, height: m, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!.makeImage()! }
		pressed[name] = (grey { 0.5 + ($0 - mean) * 0.9 }, grey { ($0 - mean - 0.17) / 0.10 })
	}
	let (relief, gone) = pressed[name]!, box = R(x: 0, y: 0, width: r.width, height: r.height / flat)
	g.saveGState(); g.clip(to: r); g.translateBy(x: r.minX, y: r.minY); g.scaleBy(x: 1, y: flat)
	if bare > 0 {
		let k = max(box.width / Double(gone.width), box.height / Double(gone.height)), w = Double(gone.width) * k, h = Double(gone.height) * k
		let whole = R(x: -(w - box.width) * at.0, y: -(h - box.height) * at.1, width: w, height: h)
		g.saveGState(); g.translateBy(x: 0, y: 2 * whole.minY + h); g.scaleBy(x: 1, y: -1); g.clip(to: whole, mask: gone); g.setAlpha(bare); g.draw(shot(name), in: whole); g.restoreGState()
	}
	g.setBlendMode(.overlay); lay(relief, box, at, 1, nil, strength); g.restoreGState()
}
func shade(_ r: R, _ c: String, _ a: Double, _ b: Double) {       // dark at one end, for words over a photograph
	let l = CGGradient(colorsSpace: space, colors: [col(c, a), col(c, b)] as CFArray, locations: [0, 1])!
	g.saveGState(); g.clip(to: r); g.drawLinearGradient(l, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX, y: r.maxY), options: []); g.restoreGState()
}
func star(_ x: Double, _ y: Double, _ q: Double, _ c: String, _ n: Int = 8, _ inner: Double = 0.62) {      // (an enamel plate's border)
	shape((0 ..< n * 2).map { let a = Double($0) * .pi / Double(n); let r = $0 % 2 == 0 ? q : q * inner; return (x + r * cos(a), y + r * sin(a)) }, c)
}

// ---- Shop boards: (Arabic, Latin, ground, letters, second colour, manner)
let boards: [(String, String, String, String, String, Int)] = [
	("فول البركة", "FOUL EL BARAKA", "b32a1e", "ffe9a8", "ffffff", 0), ("قهوة المعلم سالم", "SALEM COFFEE HOUSE", "2c4a3a", "f0d9a0", "c89a4a", 1), ("عطارة الشام", "AL SHAM SPICES", "6a2e16", "f4d58a", "e08a2a", 1), ("تحف الفانوس", "THE LANTERN ANTIQUES", "1f2f4a", "e8c268", "b8862a", 1),
	("خضار وفواكه الوادي", "FRUIT & VEGETABLES", "2f7a34", "ffffff", "ffd84a", 2), ("أقمشة الحرير", "AL HARIR TEXTILES", "7a1f3c", "f8e4c8", "d8a24a", 1), ("مكتبة القلم والورق", "PEN & PAPER BOOKSHOP", "efe6cc", "3a2a1a", "8a2a1a", 3), ("مخبز السنبلة", "AL SUNBULA BAKERY", "f2d490", "6a3410", "b85a1a", 3),
	("سجاد الأصيل", "AL ASEEL CARPETS", "4a1814", "f0cf90", "c83a2a", 1), ("تمور النخيل", "PALM DATES", "3a2414", "f2dca8", "6a8a3a", 1), ("عصائر الربيع", "SPRING JUICES", "f07a1a", "ffffff", "2a8a3a", 2), ("كشك الصباح", "MORNING KIOSK", "1a5a9a", "ffffff", "ffcf30", 2),
	("كشك الميدان", "SQUARE KIOSK", "c8281e", "ffffff", "ffd23a", 2), ("صيدلية الأمل", "AL AMAL PHARMACY", "f4f6f2", "1a7a3a", "2a9a4a", 4), ("هواتف المستقبل", "FUTURE MOBILES", "20242c", "ffffff", "2a9ae0", 2), ("حلويات السكر", "SUGAR SWEETS", "f2c4cc", "8a1a3a", "ffffff", 3),
	("مجوهرات القمر", "AL QAMAR JEWELLERY", "14161c", "e8c050", "e8c050", 1), ("عطور الياسمين", "JASMINE PERFUMES", "3a2a5a", "f0e4c8", "c8a0d8", 1), ("نحاسيات السوق القديم", "OLD SOUK COPPER", "5a2c10", "f4c27a", "e09040", 1), ("خياط الأناقة", "ELEGANCE TAILOR", "26343c", "f0f0ea", "b8a070", 1),
	("أحذية الخطوة", "AL KHATWA SHOES", "e6e0d2", "20304a", "c8402a", 3), ("بقالة البركة", "AL BARAKA GROCERY", "f8f8f4", "1a7a3a", "d8281e", 4), ("مطعم المائدة", "AL MAEDA RESTAURANT", "a01c14", "ffe8b0", "ffffff", 0), ("شاورما الزاوية", "CORNER SHAWARMA", "f0b01a", "8a1410", "ffffff", 2),
	("أسماك المرسى", "AL MARSA FISH", "0f4a6a", "ffffff", "6ac0d8", 2), ("كهرباء النور", "AL NOOR ELECTRIC", "f4d21a", "1a1a1a", "c8281e", 2), ("مفاتيح وأقفال الأمين", "KEYS & LOCKS", "2a2a2a", "f4c42a", "f4c42a", 2), ("فخار الطين", "CLAY POTTERY", "c88a5a", "3a1a0a", "f4e4c8", 3),
	("ساعات الزمن", "AL ZAMAN WATCHES", "1a3a34", "e8d8a8", "b89a50", 1), ("ألعاب الأطفال", "TOYS", "2a8ad0", "fff04a", "e8402a", 2), ("ورشة السلام", "AL SALAM WORKSHOP", "3a5a7a", "ffffff", "f0a020", 2), ("حلاق الشباب", "BARBER", "f0f0ee", "1a2a6a", "c8281e", 4),
	("مكتب الرحلة للسفر", "AL REHLA TRAVEL", "0a6a8a", "ffffff", "ffb82a", 2), ("زهور الحديقة", "GARDEN FLOWERS", "f4ece0", "a02a5a", "4a8a3a", 3), ("دراجات السرعة", "SPEED BIKES", "181818", "ff5a1a", "ffffff", 2), ("ملابس العائلة", "FAMILY WEAR", "e8d8e4", "5a1a5a", "d84a8a", 3),
	("جزارة الوادي", "AL WADI BUTCHER", "f6f2ee", "b01a14", "b01a14", 4), ("أدوات منزلية", "HOUSEWARE", "1a6a5a", "ffffff", "ffd84a", 2), ("نظارات الرؤية", "AL ROUYA OPTICS", "f2f4f6", "1a3a5a", "2a9ac0", 4), ("تصوير اللحظة", "MOMENT STUDIO", "4a1a2a", "f4e4d0", "e0a050", 1),
	("قرطاسية المعرفة", "STATIONERY", "f4e8a0", "1a3a7a", "d8402a", 3), ("خزف وفسيفساء", "TILES & MOSAIC", "1a5a7a", "f4e8c8", "5ac0b8", 1), ("عسل الجبل", "MOUNTAIN HONEY", "e8a81a", "4a2408", "fff0b0", 3), ("بن القافلة", "CARAVAN COFFEE", "2a160c", "e8c088", "a85a2a", 1),
	("سروج وجلود الفارس", "AL FARES LEATHER", "7a4a20", "f8e8c8", "3a1e0a", 1), ("أثاث البيت", "HOME FURNITURE", "d8c8a8", "4a2a14", "8a5a2a", 3), ("خيوط وأزرار", "THREAD & BUTTONS", "a83a6a", "ffffff", "f8c8d8", 2), ("بذور ومشاتل الريف", "SEEDS & PLANTS", "3a6a2a", "f4f0d0", "a8d060", 2)]
/// What the printed boards show, by their Latin names.
let shown: [String: String] = ["FRUIT & VEGETABLES": "fruit", "SPRING JUICES": "juice", "MORNING KIOSK": "coffee", "SQUARE KIOSK": "candy", "FUTURE MOBILES": "phone", "CORNER SHAWARMA": "shawarma",
	"AL MARSA FISH": "fish", "AL NOOR ELECTRIC": "bulb", "KEYS & LOCKS": "keys", "TOYS": "toys", "AL SALAM WORKSHOP": "tools", "AL REHLA TRAVEL": "travel", "SPEED BIKES": "bike", "HOUSEWARE": "kettle",
	"THREAD & BUTTONS": "thread", "SEEDS & PLANTS": "plants", "AL BARAKA GROCERY": "grocery", "BARBER": "barber", "AL WADI BUTCHER": "meat", "AL ROUYA OPTICS": "glasses"]
/// One board, twice: `form` false, its colours; true, its form (see above), each part by what it is made of.
func shopBoard(_ i: Int, _ b: (String, String, String, String, String, Int), _ w: Double, _ h: Double, form: Bool) {
	func ink(_ colour: String, _ made: String) -> String { form ? made : colour }
	let phone = "٥٥٥ " + String(format: "%04d", 1000 + (i * 1733) % 9000).map { String("٠١٢٣٤٥٦٧٨٩"["٠١٢٣٤٥٦٧٨٩".index("٠١٢٣٤٥٦٧٨٩".startIndex, offsetBy: Int(String($0))!)]) }.joined()
	switch b.5 {
	case 0:      // written by hand on tin: a brush's ground, a double line round it, letters that seem to stand out
		fill(R(x: 0, y: 0, width: w, height: h), ink(b.2, "0000ff"))
		frame(R(x: 7, y: 7, width: w - 14, height: h - 14), 5, ink(b.4, "1000ff")); frame(R(x: 16, y: 16, width: w - 32, height: h - 32), 2, ink(b.3, "1000ff"))
		say(b.0, R(x: 60, y: 15, width: w - 120, height: h - 47), ink(b.3, "2c00ff"), shadow: form ? nil : "2a0604", hand: i % 2 == 0 ? .ruqaa : .rakkas, deep: 0.075)
		say(b.1, R(x: 330, y: h - 34, width: w - 660, height: 14), ink(b.4, "1000ff"), bold: false)
		if !form { press(metal, R(x: 0, y: 0, width: w, height: h), (rnd(), rnd()), flat: 1, strength: 0.45, bare: 0) }
	case 1:      // dark board, letters cut out of brass and set off from it
		fill(R(x: 0, y: 0, width: w, height: h), ink(b.2, "000060"))
		if !form { melt(R(x: 0, y: 0, width: w, height: h), blend(b.2, "ffffff", 0.07), blend(b.2, "000000", 0.35)) }
		frame(R(x: 9, y: 9, width: w - 18, height: h - 18), 4, ink(b.4, "780040"))
		let left = i % 3 == 0
		say(b.0, R(x: left ? w * 0.33 : 60, y: 17, width: w * 0.61, height: h - 36), ink(b.3, "ff5000"), hand: [.amiri, .kufi, .gulzar, .amiri, .ruqaa][i % 5], gilt: form ? nil : "fffbe8")
		let x = left ? 34.0 : w * 0.70, m = w * 0.27
		fill(R(x: left ? w * 0.31 : w * 0.685, y: 26, width: 2.5, height: h - 52), ink(b.4, "780040"))
		say(b.1, R(x: x, y: h * 0.27, width: m, height: 24), ink(b.4, "a02000"), bold: false); say("ت: " + phone, R(x: x + 30, y: h * 0.58, width: m - 60, height: 22), ink(blend(b.4, "ffffff", 0.25), "0c2000"), bold: false)
	case 2:      // printed sheet over a box of tubes: all of it is lit
		fill(R(x: 0, y: 0, width: w, height: h), ink(b.2, "009000"))
		if !form {
			melt(R(x: 0, y: 0, width: w, height: h), blend(b.2, "ffffff", 0.16), blend(b.2, "000000", 0.22))
			for y in [h * 0.28, h * 0.72] { g.setAlpha(0.05); fill(R(x: 0, y: y - 13, width: w, height: 26), "ffffff"); g.setAlpha(1) }      // (its tubes)
		}
		// Its photograph: at one end, melting into the board's colour or cut slanting with a stripe along the cut.
		let r = R(x: w * 0.66, y: 0, width: w * 0.34, height: h), what = shown[b.1]!
		if !form {
			if i % 2 == 0 { photo(what, r, edge: ramp(0.02, 0.42)) } else {
				g.saveGState(); g.beginPath(); g.move(to: CGPoint(x: w * 0.735, y: 0)); for q in [(w, 0.0), (w, h), (w * 0.685, h)] { g.addLine(to: CGPoint(x: q.0, y: q.1)) }; g.closePath(); g.clip(); photo(what, r); g.restoreGState()
			}
		}
		if i % 2 == 1 { shape([(w * 0.727, 0), (w * 0.739, 0), (w * 0.689, h), (w * 0.677, h)], ink(b.4, "00c000")) }
		round(R(x: w * 0.795, y: h * 0.77, width: w * 0.19, height: h * 0.19), 7, ink(b.2, "008000"))
		say(phone, R(x: w * 0.81, y: h * 0.805, width: w * 0.16, height: h * 0.12), ink(b.3, "00c000"))
		say(b.0, R(x: 26, y: 9, width: w * 0.655, height: h - 44), ink(b.3, "00ff00"), hand: i % 3 == 1 ? .jomhuria : .lalezar, rim: form ? nil : (blend(b.2, "000000", 0.55), 4))
		say(b.1, R(x: 40, y: h - 29, width: w * 0.42, height: 16), ink(b.3, "00e000"))
	case 3:      // planks painted pale, the letters by brush
		let at = (Double((i * 37) % 100) / 100, Double((i * 61) % 100) / 100), all = R(x: 0, y: 0, width: w, height: h)
		fill(all, ink(b.2, "100000")); if form { g.saveGState(); g.scaleBy(x: 1, y: 0.55); lay(inked(planks, ["000000", "0c0000", "200000"], flat: false, soft: 1024, out: 1024), R(x: 0, y: 0, width: w, height: h / 0.55), at, 1, nil, 1); g.restoreGState() }
		fill(R(x: 0, y: 0, width: w, height: 8), ink(b.4, "300000")); fill(R(x: 0, y: h - 8, width: w, height: 8), ink(b.4, "300000"))
		say(b.0, R(x: 70, y: 13, width: w - 140, height: h - 44), ink(b.3, "2c0000"), shadow: form ? nil : blend(b.2, b.4, 0.65), hand: [.katibeh, .ruqaa, .gulzar][i % 3], deep: 0.05)
		say(b.1, R(x: 330, y: h - 29, width: w - 660, height: 15), ink(b.4, "1c0000"), bold: false)
		if !form { press(planks, all, at, flat: 0.55, strength: 0.95, bare: 0.8) }
	// (A cross for the pharmacy alone, and green: the red one is the ambulances' own and may not be borrowed.)
	default:     // white acrylic, letters standing out of it with light in them, a coloured foot
		fill(R(x: 0, y: 0, width: w, height: h), ink(b.2, "002800"))
		if !form { melt(R(x: 0, y: 0, width: w, height: h * 0.8), "ffffff", blend(b.2, "8a8a86", 0.25)) }
		fill(R(x: 0, y: h * 0.80, width: w, height: h * 0.20), ink(b.4, "207000"))
		say(b.0, R(x: w * 0.22, y: 8, width: w * 0.74, height: h * 0.66), ink(b.3, "ffff00"), hand: i % 2 == 0 ? .kufi : .plex); say(b.1, R(x: w * 0.3, y: h * 0.83, width: w * 0.42, height: h * 0.13), ink("ffffff", "20d000")); say(phone, R(x: w * 0.76, y: h * 0.83, width: w * 0.2, height: h * 0.13), ink("ffffff", "20d000"))
		if let what = shown[b.1] {          // (a printed film over the end of the acrylic)
			if !form { photo(what, R(x: 0, y: 0, width: w * 0.20, height: h * 0.80)) }
			fill(R(x: w * 0.20, y: 0, width: 4, height: h * 0.80), ink(b.4, "207000"))
		} else {
			dot(w * 0.115, h * 0.4, 41, ink(b.4, "c0ff00")); fill(R(x: w * 0.115 - 9, y: h * 0.4 - 27, width: 18, height: 54), ink("ffffff", "ffff00")); fill(R(x: w * 0.115 - 27, y: h * 0.4 - 9, width: 54, height: 18), ink("ffffff", "ffff00"))
		}
	}
	for x in [15.0, w * 0.33, w * 0.67, w - 15] { for y in [13.0, h - 13] { dot(x, y, 4.5, ink("4a4038", "5000ff"), form ? 1 : 0.9); if !form { dot(x - 1, y - 1.4, 2, "a8a096", 0.7) } } }     // its screws
}
for (i, r) in cells(0, 0.375, 4, 12).enumerated() {
	inside(r) { w, h in shopBoard(i, boards[i], w, h, form: false) }
	g = form_; inside(r) { w, h in shopBoard(i, boards[i], w, h, form: true) }; g = print_
}

// ---- Posters (drawn squat: they are shown 1.3 times as tall as wide): (title, line, ground, letters, second colour, photograph, manner)
let bills: [(String, String, String, String, String, String, Int)] = [
	("ليلة العود", "حفل موسيقي · الخميس ٨ مساءً", "1c1410", "f0c878", "b8602a", "oud", 3), ("سرّ المدينة القديمة", "فيلم الموسم · الآن في السينما", "140c0a", "f4e4c4", "a8281a", "oldcity", 0),
	("مباراة القمة", "ملعب المدينة · الجمعة ٧ مساءً", "0c2a1a", "ffffff", "f4d03a", "ball", 0), ("شاي الغزالة", "طعم الصباح", "8a1c12", "ffffff", "8a1c12", "tea", 1),
	("مهرجان التمور", "كل يوم حتى نهاية الموسم", "f0e0c0", "5a2a10", "6a3414", "dates", 1), ("صابون الغار", "نقيّ كما كان", "e4ead4", "2a4a2a", "5a7a3a", "soap", 2),
	("معرض الخط العربي", "دار الفنون · مجاناً", "f2ead8", "1a1a1a", "8a2a1a", "calligraphy", 2), ("ملاهي المدينة", "للعائلة · كل ليلة", "0e1c3a", "ffe070", "a01420", "fair", 0),
	("قهوة القافلة", "محمّصة على الفحم", "1e100a", "f4d8a8", "7a3a1a", "coffee", 0), ("للإيجار", "شقة غرفتان وصالة · الدور الثالث", "f8f4e4", "1a2a6a", "c8281e", "", 9),
	("دروس تقوية", "رياضيات · لغة عربية · علوم", "e8f0f8", "1a4a8a", "a86a10", "", 9), ("بطولة الشطرنج", "نادي الحي · السبت", "e8e0d0", "1a1a1a", "6a1a1a", "chess", 2),
	("الفانوس السحري", "مسرح العرائس", "1a1020", "ffd890", "7a2a4a", "lantern", 0), ("سباق الدراجات", "من البحر إلى الميدان", "f4f0e6", "14506a", "14506a", "race", 1),
	("أسبوع التراث", "أزياء · حرف · طعام", "3a180c", "f8e4c0", "8a4a1a", "heritage", 0), ("مطلوب عمال", "ورشة نجارة · خبرة سنتين", "fff8b0", "1a1a1a", "c8281e", "", 9)]
for (i, r) in cells(0.375, 0.625, 8, 2).enumerated() {
	let b = bills[i]
	inside(r) { w, h0 in
		g.scaleBy(x: 1, y: 1 / 1.3)
		let h = h0 * 1.3, hand: Hand = b.6 == 9 ? .ruqaa : [.rakkas, .amiri, .lalezar, .ruqaa, .amiri, .gulzar, .katibeh, .jomhuria][i % 8]
		fill(R(x: 0, y: 0, width: w, height: h), b.2)
		switch b.6 {
		case 0:      // the photograph over all of it, dark behind the title above and the line below
			photo(b.5, R(x: 0, y: 0, width: w, height: h)); shade(R(x: 0, y: 0, width: w, height: h * 0.46), b.2, 0.92, 0); shade(R(x: 0, y: h * 0.70, width: w, height: h * 0.30), b.2, 0, 0.95)
			say(b.0, R(x: 40, y: 40, width: w - 80, height: 130), b.3, shadow: "0a0606", hand: hand, deep: 0.02)
			fill(R(x: w * 0.5 - 60, y: h - 104, width: 120, height: 3), b.4); say(b.1, R(x: 50, y: h - 84, width: w - 100, height: 40), b.3)
		case 1:      // the photograph below, the title on the bill's own ground above it
			photo(b.5, R(x: 0, y: h * 0.33, width: w, height: h * 0.67)); fill(R(x: 0, y: h * 0.33 - 5, width: w, height: 5), b.4)
			say(b.0, R(x: 40, y: 34, width: w - 80, height: h * 0.33 - 78), b.3, hand: hand)
			fill(R(x: 0, y: h - 76, width: w, height: 76), b.4); say(b.1, R(x: 40, y: h - 57, width: w - 80, height: 38), "ffffff")
		case 2:      // an art printer's: a wide margin, the photograph framed in it, small words
			photo(b.5, R(x: 34, y: 34, width: w - 68, height: h * 0.60)); frame(R(x: 34, y: 34, width: w - 68, height: h * 0.60), 1.5, b.3)
			say(b.0, R(x: 50, y: h * 0.60 + 58, width: w - 100, height: h * 0.40 - 150), b.3, hand: hand); fill(R(x: w * 0.5 - 40, y: h - 82, width: 80, height: 2.5), b.4)
			say(b.1, R(x: 70, y: h - 66, width: w - 140, height: 32), b.4, bold: false)
		case 3:      // two inks
			lay(inked(b.5, [b.2, b.4, b.3], flat: false), R(x: 0, y: 0, width: w, height: h), (0.5, 0.5), 1, nil, 1); shade(R(x: 0, y: h * 0.62, width: w, height: h * 0.38), b.2, 0, 0.98)
			say(b.0, R(x: 40, y: h - 214, width: w - 80, height: 116), b.3, shadow: "0a0606", hand: hand, deep: 0.02); say(b.1, R(x: 50, y: h - 74, width: w - 100, height: 38), b.3)
		default:     // a sheet somebody printed at home, its telephone number on slips to tear off
			say(b.0, R(x: 34, y: 34, width: w - 68, height: 150), b.3, hand: hand); say(b.1, R(x: 44, y: 206, width: w - 88, height: 44), b.4)
			for k in 0 ..< 6 { fill(R(x: 60, y: h * 0.42 + Double(k) * 44, width: w - 120 - rnd(0, 120), height: 10), b.3, 0.35) }
			for k in 0 ..< 8 { fill(R(x: 8 + Double(k) * (w - 16) / 8, y: h * 0.84, width: 2, height: h * 0.16), "888888"); g.saveGState(); g.translateBy(x: 8 + (Double(k) + 0.5) * (w - 16) / 8, y: h * 0.92); g.rotate(by: .pi / 2); say("٥٥٥ ٠١٢٣", R(x: -44, y: -9, width: 88, height: 18), b.3, bold: false); g.restoreGState() }
		}
		if i % 3 != 0 { frame(R(x: 4, y: 4, width: w - 8, height: h - 8), 8, "f4f0e6") }      // (the printer's white margin)
		for _ in 0 ..< 5 { let x = rnd(0, w); g.setAlpha(0.35); stroke([(x, 0), (x + rnd(-30, 30), h)], 1.2, "8a8478"); g.setAlpha(1) }     // where it was folded
	}
}

// ---- Advertisements painted on walls: a photograph copied in a few flat colours, as the painters do it, the plaster coming through
let walls: [(String, String, String, String, String, String, Double)] = [
	("شاي الغزالة", "كوب يجمع الأحباب", "1f5a4a", "f4e2b0", "d8902a", "kettle", 0.95), ("صابون الغار", "من زيت الزيتون", "e4d8a8", "2f5a2c", "8aa040", "olives", 0.5),
	("شراب التوت", "بارد · طازج · كل يوم", "a02030", "fff0d8", "f4b84a", "berries", 0.6), ("دهانات قوس المطر", "لون بيتك بيدك", "2a5a9a", "ffffff", "f4c42a", "paint", 0.5)]
for (i, r) in cells(0.625, 0.75, 4, 1).enumerated() {
	let b = walls[i]
	inside(r) { w, h in
		fill(R(x: 0, y: 0, width: w, height: h), b.2)
		frame(R(x: 14, y: 14, width: w - 28, height: h - 28), 9, b.4); frame(R(x: 30, y: 30, width: w - 60, height: h - 60), 3, b.3)
		let r = R(x: 31, y: 31, width: w * 0.38, height: h - 62); lay(painted(b.5, 9), r, (b.6, 0.5), 1, nil, 1); fill(R(x: r.maxX, y: 31, width: 5, height: h - 62), b.4)
		say(b.0, R(x: w * 0.45, y: h * 0.13, width: w * 0.49, height: h * 0.48), b.3, shadow: "101010", hand: i % 2 == 0 ? .ruqaa : .rakkas); say(b.1, R(x: w * 0.46, y: h * 0.68, width: w * 0.44, height: h * 0.16), b.4, hand: .ruqaa)
	}
}

// ---- Street plates: (Arabic, Latin, ground, letters, border, manner)
let plates: [(String, String, String, String, String, Int)] = [
	("شارع المعز لدين الله الفاطمي", "AL MUIZZ LI DIN ALLAH ST.", "14408a", "ffffff", "ffffff", 0), ("شارع جوهر القائد", "GAWHAR AL QAED ST.", "14408a", "ffffff", "ffffff", 0),
	("سوق الحميدية", "SOUQ AL HAMIDIYAH", "123a6a", "ffffff", "d8c890", 1), ("سوق مدحت باشا", "SOUQ MIDHAT PASHA", "123a6a", "ffffff", "d8c890", 1),
	("شارع ويغان", "RUE WEYGAND", "1a2f6a", "ffffff", "ffffff", 2), ("شارع الأمير بشير", "RUE EMIR BECHIR", "1a2f6a", "ffffff", "ffffff", 2),
	("شارع الثميري", "Al Thumairi St.", "6a3f22", "ffffff", "e8d8b0", 3), ("شارع الإمام تركي بن عبدالله", "Imam Turki Bin Abdullah St.", "0f6a48", "ffffff", "ffffff", 3),
	("سوق العلوي", "Souq Al Alawi", "6a3f22", "ffffff", "e8d8b0", 3), ("شارع قابل", "Qabil St.", "6a3f22", "ffffff", "e8d8b0", 3),
	("شارع الفهيدي", "AL FAHIDI STREET", "f4f4f0", "15356a", "15356a", 4), ("شارع الحصن", "AL HISN STREET", "f4f4f0", "15356a", "15356a", 4),
	("سوق الذهب", "GOLD SOUQ", "f4f4f0", "15356a", "b8902a", 4), ("شارع السوق الكبير", "AL SOUQ AL KABEER STREET", "f4f4f0", "15356a", "15356a", 4),
	("شارع حمدان بن محمد", "HAMDAN BIN MOHAMMED ST", "0e4a4e", "ffffff", "ffffff", 3), ("شارع الحصن", "AL HISN ST", "0e4a4e", "ffffff", "ffffff", 3),
	("طريق الملك فهد", "King Fahd Rd.", "0f6a48", "ffffff", "ffffff", 3), ("شارع العليا", "Al Olaya St.", "0f6a48", "ffffff", "ffffff", 3),
	("شارع الحمراء", "Al Hamra St.", "15508a", "ffffff", "ffffff", 3), ("طريق الأندلس", "Al Andalus Rd.", "15508a", "ffffff", "ffffff", 3),
	("شارع طلعت حرب", "TALAAT HARB ST.", "14408a", "ffffff", "ffffff", 0), ("شارع قصر النيل", "KASR EL NIL ST.", "14408a", "ffffff", "ffffff", 0),
	("شارع البلدية", "Al Baladiya Ave.", "0e5a3a", "ffffff", "ffffff", 0), ("شارع الزبير باشا", "Zubeir Pasha St.", "0e5a3a", "ffffff", "ffffff", 0),
	("شارع الهاشمي", "AL HASHIMI ST.", "1a5a8a", "ffffff", "e8e0c8", 1), ("شارع الملك فيصل", "KING FAISAL ST.", "1a5a8a", "ffffff", "e8e0c8", 1),
	("شارع الحارة الكبيرة", "Al Hara Al Kabira St.", "f0ece0", "0e4a2a", "0e4a2a", 4), ("شارع درغوت", "Dargout St.", "f0ece0", "0e4a2a", "0e4a2a", 4),
	("شارع أرباجي عبد الرحمن", "RUE ARBADJI ABDERRAHMANE", "173f86", "ffffff", "ffffff", 2), ("شارع أحمد بوزرينة", "RUE AHMED BOUZRINA", "173f86", "ffffff", "ffffff", 2),
	("شارع الرشيد", "AL RASHEED STREET", "123f7a", "ffffff", "e0c878", 1), ("شارع المتنبي", "AL MUTANABBI STREET", "123f7a", "ffffff", "e0c878", 1)]
for (i, r) in cells(0.75, 0.875, 8, 4).enumerated() {
	let b = plates[i]
	g = form_; inside(r) { w, h in fill(R(x: 0, y: 0, width: w, height: h), "3000d0"); fill(R(x: 12, y: 12, width: w - 24, height: h - 24), "0000d0") }; g = print_
	inside(r) { w, h in
		fill(R(x: 0, y: 0, width: w, height: h), b.2)
		switch b.5 {
		case 0: frame(R(x: 7, y: 7, width: w - 14, height: h - 14), 4, b.4); say(b.0, R(x: 28, y: 15, width: w - 56, height: h * 0.5), b.3); say(b.1, R(x: 70, y: h * 0.74, width: w - 140, height: h * 0.14), b.3)
		case 1: frame(R(x: 6, y: 6, width: w - 12, height: h - 12), 3, b.4); for k in 0 ..< 13 { for y in [15.0, h - 15] { star(26 + Double(k) * (w - 52) / 12, y, 8, b.4) } }; say(b.0, R(x: 34, y: 26, width: w - 68, height: h * 0.4), b.3); say(b.1, R(x: 80, y: h * 0.68, width: w - 160, height: h * 0.13), b.4)
		case 2: frame(R(x: 5, y: 5, width: w - 10, height: h - 10), 4, b.4, 12); say(b.0, R(x: 90, y: 14, width: w - 120, height: h * 0.42), b.3); say(b.1, R(x: 90, y: h * 0.62, width: w - 120, height: h * 0.2), b.3); fill(R(x: 18, y: 18, width: 56, height: h - 36), "ffffff"); say(i % 2 == 0 ? "٣" : "٧", R(x: 28, y: 34, width: 36, height: h - 68), b.2)
		case 3: round(R(x: 4, y: 4, width: w - 8, height: h - 8), 14, b.4); round(R(x: 9, y: 9, width: w - 18, height: h - 18), 10, b.2); say(b.0, R(x: 26, y: 15, width: w - 52, height: h * 0.46), b.3); say(b.1, R(x: 40, y: h * 0.68, width: w - 80, height: h * 0.18), b.3, bold: false)
		default: fill(R(x: 0, y: h * 0.76, width: w, height: h * 0.24), b.4); say(b.0, R(x: 26, y: 12, width: w - 52, height: h * 0.52), b.3); say(b.1, R(x: 40, y: h * 0.8, width: w - 80, height: h * 0.14), b.2)
		}
		for x in [14.0, w - 14] { dot(x, h / 2, 6, "7a4a2a", 0.7); fill(R(x: x - 1.5, y: h / 2, width: 3, height: 36), "7a4a2a", 0.3) }
	}
}

// ---- Price cards, house numbers, labels and papers, banners
let cards = ["١٥", "كيلو ٢٠", "طازج", "بلدي", "٧٫٥", "عرض اليوم", "٣ بـ ١٠", "٢٥", "ممتاز", "كيلو ١٢", "حلو", "٤٠", "نصف كيلو ٨", "جديد", "١٨", "أصلي"]
for (i, r) in cells(0.875, 0.9375, 8, 2, 0, 0.5).enumerated() {
	inside(r) { w, h in
		fill(R(x: 0, y: 0, width: w, height: h), ["f4ecd0", "f4e04a", "ffffff", "f0a848"][i % 4]); frame(R(x: 6, y: 6, width: w - 12, height: h - 12), 3, i % 3 == 0 ? "c8281e" : "2a2a2a")
		say(cards[i], R(x: 24, y: 22, width: w - 48, height: h - 44), ["b81c14", "1a1a1a", "1a3a8a", "1a1a1a"][i % 4], hand: .ruqaa)
	}
}
func digits(_ n: Int, _ eastern: Bool) -> String { eastern ? String(String(n).map { "٠١٢٣٤٥٦٧٨٩"["٠١٢٣٤٥٦٧٨٩".index("٠١٢٣٤٥٦٧٨٩".startIndex, offsetBy: Int(String($0))!)] }) : String(n) }
let doors = [7, 12, 18, 23, 31, 4, 46, 52, 9, 15, 27, 63, 38, 71, 86, 94, 2, 11, 24, 35, 48, 57, 66, 79, 5, 13, 21, 32, 44, 58, 67, 73]
for (i, r) in cells(0.875, 0.9375, 16, 2, 0.5, 1).enumerated() {
	inside(r) { w, h in
		let k = [("14408a", "ffffff"), ("f4f0e4", "14408a"), ("0f6a48", "ffffff"), ("7a2a1a", "f4e4c0")][i % 4]
		fill(R(x: 0, y: 0, width: w, height: h), k.0); frame(R(x: 7, y: 7, width: w - 14, height: h - 14), 4, k.1); say(digits(doors[i], i < 24), R(x: 26, y: 30, width: w - 52, height: h - 60), k.1)
	}
}
let labels = [("زيت الزيتون", "3a6a2a", "f4e8a0", "olives"), ("سمن البادية", "c8901a", "6a1a10", "desert"), ("طماطم الحقل", "c8281e", "ffffff", "tomato"), ("جبن المزرعة", "2a6ab0", "ffffff", "cheese"), ("زيتون أسود", "8a6a1a", "fff4c8", "olives2"), ("حلاوة طحينية", "7a3a1a", "f8dca0", "almonds"), ("شاي الغزالة", "a81c14", "ffd860", "tea"), ("ملح البحر", "1a4a7a", "ffffff", "sea")]
for (i, r) in cells(0.9375, 1, 8, 2, 0, 0.5).enumerated() {
	inside(r) { w, h in
		if i < 8 {
			let b = labels[i]
			fill(R(x: 0, y: 0, width: w, height: h), b.1); frame(R(x: 6, y: 6, width: w - 12, height: h - 12), 3, b.2); say(b.0, R(x: 20, y: 14, width: w - 40, height: h * 0.36), b.2); photo(b.3, R(x: 9, y: h * 0.50, width: w - 18, height: h * 0.50 - 9))
		} else {
			fill(R(x: 0, y: 0, width: w, height: h), "e4dfd0"); say(["جريدة الساحة", "الصباح", "أخبار السوق", "الميدان"][i % 4], R(x: 40, y: 7, width: w - 80, height: 24), i % 2 == 0 ? "a01414" : "1a1a1a"); fill(R(x: 8, y: 36, width: w - 16, height: 2), "2a2a2a")
			for c in 0 ..< 3 { for l in 0 ..< 13 { if c == i % 3 && l < 6 { continue }; fill(R(x: 10 + Double(c) * (w - 14) / 3, y: 44 + Double(l) * 6.2, width: (w - 14) / 3 - 8 - (l % 5 == 4 ? rnd(10, 40) : 0), height: 2.6), "5a5850") } }
			lay(inked(["oldcity", "stadium", "desert", "fruit"][i % 4], ["2a2824", "e4dfd0"], flat: false, soft: 120, out: 240), R(x: 10 + Double(i % 3) * (w - 14) / 3, y: 44, width: (w - 14) / 3 - 8, height: 36), (0.5, 0.5), 1, nil, 1)
		}
	}
}
let cloths = [("تخفيضات الموسم · أسعار لا تفوّت", "f0ece0", "b81c14", "14408a"), ("أهلاً وسهلاً بزوّار السوق القديم", "0f5a3a", "ffffff", "f4d04a"), ("مبارك الافتتاح", "b81c1c", "ffffff", "ffd84a"), ("معرض الحرف اليدوية · من الأربعاء إلى السبت", "f4e8c0", "3a2410", "b8602a")]
for (i, r) in cells(0.9375, 1, 2, 2, 0.5, 1).enumerated() {
	let b = cloths[i]
	inside(r) { w, h in fill(R(x: 0, y: 0, width: w, height: h), b.1); fill(R(x: 0, y: 8, width: w, height: 5), b.3); fill(R(x: 0, y: h - 13, width: w, height: 5), b.3); say(b.0, R(x: 70, y: 20, width: w - 140, height: h - 42), b.2, hand: i % 2 == 0 ? .rakkas : .ruqaa) }
}

for (sheet, path) in [(print_, args[4]), (form_, args[5])] {
	let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!
	CGImageDestinationAddImage(out, sheet.makeImage()!, nil)
	print(CGImageDestinationFinalize(out) ? "print sheet: \(path)" : "NOT written")
}

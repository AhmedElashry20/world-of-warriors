// Draws the streets' printed sheet: shop boards, posters, painted advertisements, street plates, price cards,
// house numbers, labels, banners. macOS sets the Arabic letters (CoreText); the fonts are the game's own.
// Every shop, brand and film here is made up; the streets' names are the streets' own.
// Usage: swift print_sheet.swift <folder of the fonts> <out.png>
import CoreGraphics
import CoreText
import Foundation
import ImageIO

let args = CommandLine.arguments
let side = 4096.0
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let g = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
g.translateBy(x: 0, y: side)
g.scaleBy(x: 1, y: -1)      // from the top left down, as the sheet's numbers go
g.setShouldAntialias(true)
var dice: UInt64 = 20261229
func rnd() -> Double { dice = dice &* 6364136223846793005 &+ 1442695040888963407; return Double((dice >> 33) & 0xffffff) / Double(0x1000000) }
func rnd(_ a: Double, _ b: Double) -> Double { a + (b - a) * rnd() }

for f in ["IBMPlexSansArabic-Bold.ttf", "IBMPlexSansArabic-Regular.ttf"] {
	CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: args[1] + "/" + f) as CFURL, .process, nil)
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
/// Words in the middle of `r`, as large as fit it.
func say(_ s: String, _ r: R, _ c: String, bold: Bool = true, shadow: String? = nil) {
	let name = bold ? "IBMPlexSansArabic-Bold" : "IBMPlexSansArabic-Regular"
	func made(_ size: Double, _ c: String) -> CTLine {
		let a = [kCTFontAttributeName: CTFontCreateWithName(name as CFString, size, nil), kCTForegroundColorAttributeName: col(c)] as CFDictionary
		return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, a)!)
	}
	let b = CTLineGetBoundsWithOptions(made(100, c), .useGlyphPathBounds)
	let size = 100 * min(r.width / max(1, b.width), r.height / max(1, b.height))
	let k = size / 100
	for (tint, d) in [(shadow, size * 0.05), (Optional(c), 0)] {
		guard let tint = tint else { continue }
		g.saveGState()
		g.translateBy(x: r.midX - b.midX * k + d, y: r.midY + b.midY * k + d)
		g.scaleBy(x: 1, y: -1)
		g.textMatrix = .identity
		g.textPosition = .zero
		CTLineDraw(made(size, tint), g)
		g.restoreGState()
	}
}
func cells(_ y0: Double, _ y1: Double, _ across: Int, _ down: Int, _ x0: Double = 0, _ x1: Double = 1) -> [R] {
	let w = (x1 - x0) * side / Double(across), h = (y1 - y0) * side / Double(down)
	return (0 ..< across * down).map { R(x: x0 * side + Double($0 % across) * w, y: y0 * side + Double($0 / across) * h, width: w, height: h) }
}
/// Everything drawn in `r` alone, in its own axes.
func inside(_ r: R, _ draw: (Double, Double) -> Void) { g.saveGState(); g.clip(to: r); g.translateBy(x: r.minX, y: r.minY); draw(r.width, r.height); g.restoreGState() }

fill(R(x: 0, y: 0, width: side, height: side), "c8c0b0")

// ---- Small pictures for the boards and the bills

func star(_ x: Double, _ y: Double, _ q: Double, _ c: String, _ n: Int = 8, _ inner: Double = 0.62) {
	shape((0 ..< n * 2).map { let a = Double($0) * .pi / Double(n); let r = $0 % 2 == 0 ? q : q * inner; return (x + r * cos(a), y + r * sin(a)) }, c)
}
func tea(_ x: Double, _ y: Double, _ q: Double, _ c: String = "a8431a") {
	shape([(x - q * 0.55, y - q), (x + q * 0.55, y - q), (x + q * 0.32, y - q * 0.1), (x + q * 0.5, y + q * 0.75), (x - q * 0.5, y + q * 0.75), (x - q * 0.32, y - q * 0.1)], "e8ece8")
	shape([(x - q * 0.46, y - q * 0.7), (x + q * 0.46, y - q * 0.7), (x + q * 0.26, y - q * 0.1), (x + q * 0.42, y + q * 0.67), (x - q * 0.42, y + q * 0.67), (x - q * 0.26, y - q * 0.1)], c)
	g.setFillColor(col("e8ece8")); g.fillEllipse(in: R(x: x - q, y: y + q * 0.72, width: 2 * q, height: q * 0.3))
}
func palm(_ x: Double, _ y: Double, _ q: Double, _ c: String) {
	stroke([(x - q * 0.1, y + q), (x, y + q * 0.2), (x, y - q * 0.3)], q * 0.14, c)
	for i in 0 ..< 9 { let a = -Double.pi * (0.04 + 0.92 * Double(i) / 8); stroke((0 ... 6).map { let t = Double($0) / 6; return (x + cos(a) * q * t, y - q * 0.3 + sin(a) * q * 0.75 * t + q * 0.65 * t * t) }, q * 0.08, c) }
}
func fanous(_ x: Double, _ y: Double, _ q: Double, _ c: String, _ light: String) {
	shape([(x - q * 0.45, y - q * 0.35), (x, y - q), (x + q * 0.45, y - q * 0.35)], c)
	shape([(x - q * 0.36, y - q * 0.32), (x + q * 0.36, y - q * 0.32), (x + q * 0.28, y + q * 0.6), (x - q * 0.28, y + q * 0.6)], light)
	for d in [-0.36, 0.0, 0.36] { stroke([(x + q * d, y - q * 0.32), (x + q * d * 0.78, y + q * 0.6)], q * 0.05, c) }
	shape([(x - q * 0.4, y + q * 0.6), (x + q * 0.4, y + q * 0.6), (x + q * 0.28, y + q * 0.85), (x - q * 0.28, y + q * 0.85)], c)
}
func roofs(_ w: Double, _ y: Double, _ h: Double, _ c: String) {
	// (Houses, wind towers and a clock tower: no place of prayer on a bill.)
	var x = -10.0
	while x < w { let q = rnd(28, 74), t = rnd(0.3, 1) * h; shape([(x, y), (x, y - t), (x + q, y - t), (x + q, y)], c); if rnd() < 0.3 { shape([(x + q * 0.3, y - t), (x + q * 0.3, y - t - h * 0.4), (x + q * 0.6, y - t - h * 0.4), (x + q * 0.6, y - t)], c) }; x += q }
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
for (i, r) in cells(0, 0.375, 4, 12).enumerated() {
	let b = boards[i]
	inside(r) { w, h in
		fill(R(x: 0, y: 0, width: w, height: h), b.2)
		switch b.5 {
		case 0:      // painted by hand: a border, flowers at its ends
			frame(R(x: 7, y: 7, width: w - 14, height: h - 14), 5, b.4); frame(R(x: 16, y: 16, width: w - 32, height: h - 32), 2, b.3)
			for x in [70.0, w - 70] { star(x, h / 2, 34, b.4); star(x, h / 2, 22, b.2, 6); dot(x, h / 2, 9, b.3) }
			say(b.0, R(x: 130, y: 20, width: w - 260, height: h - 58), b.3, shadow: "3a0a06"); say(b.1, R(x: 330, y: h - 35, width: w - 660, height: 15), b.4, bold: false)
		case 1:      // dark, letters and lines in gilt
			frame(R(x: 9, y: 9, width: w - 18, height: h - 18), 3, b.4)
			for x in [60.0, w - 60] { star(x, h / 2, 30, b.4); star(x, h / 2, 20, b.2); star(x, h / 2, 12, b.4) }
			say(b.0, R(x: 120, y: 18, width: w * 0.55, height: h - 50), b.3); say(b.1, R(x: w * 0.7, y: h * 0.4, width: w * 0.2, height: 26), b.4, bold: false)
			fill(R(x: w * 0.675, y: 26, width: 2, height: h - 52), b.4)
		case 2:      // printed: a band and a badge
			shape([(w * 0.74, 0), (w, 0), (w, h), (w * 0.68, h)], b.4); dot(w * 0.88, h / 2, 46, b.2); dot(w * 0.88, h / 2, 38, "ffffff")
			switch i % 4 { case 0: tea(w * 0.88, h / 2, 22); case 1: palm(w * 0.88, h / 2, 26, b.2); case 2: star(w * 0.88, h / 2, 26, b.2, 5, 0.45); default: dot(w * 0.88, h / 2, 20, b.2) }
			say(b.0, R(x: 26, y: 12, width: w * 0.64, height: h - 48), b.3); say(b.1, R(x: 40, y: h - 31, width: w * 0.42, height: 17), b.3, bold: false)
		case 3:      // pale, two lines ruled
			fill(R(x: 0, y: 0, width: w, height: 9), b.4); fill(R(x: 0, y: h - 9, width: w, height: 9), b.4)
			say(b.0, R(x: 150, y: 17, width: w - 300, height: h - 56), b.3); say(b.1, R(x: 330, y: h - 34, width: w - 660, height: 16), b.4, bold: false)
			for x in [80.0, w - 80] { palm(x, h / 2, 30, b.4) }
		default:     // a white lit box, a coloured foot
			fill(R(x: 0, y: h * 0.78, width: w, height: h * 0.22), b.4)
			say(b.0, R(x: w * 0.24, y: 10, width: w * 0.7, height: h * 0.62), b.3); say(b.1, R(x: w * 0.3, y: h * 0.81, width: w * 0.55, height: h * 0.14), "ffffff")
			dot(w * 0.12, h * 0.4, 38, b.4); star(w * 0.12, h * 0.4, 24, "ffffff", i % 2 == 0 ? 4 : 6, 0.5)
		}
		// Weather: rust at the screws, rain's streaks, sun.
		for x in [18.0, w - 18] { for y in [16.0, h - 16] { dot(x, y, 5, "5a4030", 0.8) } }
		for _ in 0 ..< 46 { let x = rnd(0, w), y = rnd(0, h * 0.6); fill(R(x: x, y: y, width: rnd(1, 4), height: rnd(20, h)), rnd() < 0.5 ? "3a2a1a" : "e8dcc0", rnd(0.02, 0.09)) }
	}
}

// ---- Posters (drawn squat: they are shown 1.3 times as tall as wide)
let bills: [(String, String, String, String, String, String)] = [
	("ليلة العود", "حفل موسيقي · الخميس ٨ مساءً", "1c2348", "f0c060", "d8602a", "oud"), ("سرّ المدينة القديمة", "فيلم الموسم · الآن في السينما", "5a1410", "ffe0a0", "e8902a", "film"),
	("مباراة القمة", "ملعب المدينة · الجمعة ٧ مساءً", "0f5a34", "ffffff", "f4d03a", "ball"), ("شاي الغزالة", "طعم الصباح", "b8281c", "ffffff", "f4c040", "tea"),
	("مهرجان التمور", "كل يوم حتى نهاية الموسم", "e8c88a", "5a2a10", "3a7a3a", "palm"), ("صابون الغار", "نقيّ كما كان", "dfe8c8", "2a5a2a", "6a8a3a", "soap"),
	("معرض الخط العربي", "دار الفنون · مجاناً", "f2ead8", "1a1a1a", "b03a2a", "star"), ("السيرك الكبير", "للعائلة · في ساحة السوق", "f4b01a", "a01420", "1a4a9a", "tent"),
	("قهوة القافلة", "محمّصة على الفحم", "3a1e10", "f4d8a8", "b8602a", "tea"), ("للإيجار", "شقة غرفتان وصالة · الدور الثالث", "f8f4e4", "1a2a6a", "c8281e", "text"),
	("دروس تقوية", "رياضيات · لغة عربية · علوم", "e8f0f8", "1a4a8a", "e8a020", "text"), ("بطولة الشطرنج", "نادي الحي · السبت", "e8e0d0", "1a1a1a", "8a2a2a", "chess"),
	("الفانوس السحري", "مسرح العرائس", "2a1a4a", "ffd070", "d83a6a", "fanous"), ("سباق الدراجات", "من البحر إلى الميدان", "1a7a9a", "ffffff", "ffb020", "sun"),
	("أسبوع التراث", "أزياء · حرف · طعام", "8a3a1a", "f8e4c0", "e0a040", "roofs"), ("مطلوب عمال", "ورشة نجارة · خبرة سنتين", "fff8b0", "1a1a1a", "c8281e", "text")]
for (i, r) in cells(0.375, 0.625, 8, 2).enumerated() {
	let b = bills[i]
	inside(r) { w, h0 in
		g.scaleBy(x: 1, y: 1 / 1.3)
		let h = h0 * 1.3
		fill(R(x: 0, y: 0, width: w, height: h), b.2)
		if b.5 != "text" { for k in 0 ..< 24 { let a = Double(k) * .pi / 12; if k % 2 == 0 { shape([(w / 2, h * 0.52), (w / 2 + 800 * cos(a), h * 0.52 + 800 * sin(a)), (w / 2 + 800 * cos(a + .pi / 12), h * 0.52 + 800 * sin(a + .pi / 12))], b.2); g.setFillColor(col(b.4, 0.16)); g.beginPath(); g.move(to: CGPoint(x: w / 2, y: h * 0.52)); g.addLine(to: CGPoint(x: w / 2 + 800 * cos(a), y: h * 0.52 + 800 * sin(a))); g.addLine(to: CGPoint(x: w / 2 + 800 * cos(a + .pi / 12), y: h * 0.52 + 800 * sin(a + .pi / 12))); g.fillPath() } } }
		let cx = w / 2, cy = h * 0.52
		switch b.5 {
		case "oud":
			dot(cx, cy, 170, b.4, 0.9); g.setFillColor(col("7a3a14")); g.fillEllipse(in: R(x: cx - 82, y: cy - 60, width: 164, height: 190)); stroke([(cx, cy - 40), (cx + 8, cy - 190), (cx + 60, cy - 214)], 20, "3a1a0a"); dot(cx, cy + 10, 26, "2a1408"); star(cx, cy + 10, 20, "c88a4a", 6)
			for d in stride(from: -9.0, through: 9, by: 4.5) { stroke([(cx + d, cy + 90), (cx + 6 + d * 0.5, cy - 185)], 1.4, "f4e4c0") }
		case "film":
			dot(cx, cy - 20, 150, b.4); roofs(w, h * 0.8, 170, "2a0a0a"); fill(R(x: 0, y: h * 0.8, width: w, height: h * 0.2), "2a0a0a")
			shape([(cx - 34, h * 0.8), (cx - 26, cy + 10), (cx - 12, cy - 10), (cx + 12, cy - 10), (cx + 26, cy + 10), (cx + 34, h * 0.8)], "0a0404"); dot(cx, cy - 34, 22, "0a0404")
		case "ball":
			dot(cx, cy, 128, "ffffff"); for k in 0 ..< 5 { let a = Double(k) * .pi * 0.4 - .pi / 2; star(cx + 84 * cos(a), cy + 84 * sin(a), 26, "1a1a1a", 5, 0.8); stroke([(cx, cy), (cx + 84 * cos(a), cy + 84 * sin(a))], 5, "1a1a1a") }; star(cx, cy, 36, "1a1a1a", 5, 0.8)
		case "tea": dot(cx, cy, 160, b.4); tea(cx, cy, 96); for d in [-22.0, 14.0] { stroke((0 ... 8).map { let t = Double($0) / 8; return (cx + d + 12 * sin(t * 7), cy - 105 - 80 * t) }, 7, "ffffff") }
		case "palm": dot(cx, cy - 20, 150, "f4e4b8"); palm(cx, cy + 30, 150, b.4); for _ in 0 ..< 14 { dot(cx + rnd(-40, 40), cy - 30 + rnd(0, 44), 10, "7a2a10") }
		case "soap": round(R(x: cx - 120, y: cy - 60, width: 240, height: 150), 26, b.4); round(R(x: cx - 100, y: cy - 42, width: 200, height: 112), 18, "9ab04a"); star(cx, cy + 14, 44, "e8f0c8", 8, 0.7); for _ in 0 ..< 16 { dot(cx + rnd(-170, 170), cy + rnd(-150, -50), rnd(8, 24), "ffffff", 0.75) }
		case "star": star(cx, cy, 160, b.4); star(cx, cy, 120, b.2); star(cx, cy, 92, "1a4a6a"); star(cx, cy, 50, b.2); star(cx, cy, 26, b.4)
		case "tent": for k in 0 ..< 8 { shape([(cx, cy - 150), (cx - 180 + Double(k) * 45, cy + 20), (cx - 135 + Double(k) * 45, cy + 20)], k % 2 == 0 ? "a01420" : "ffffff") }; for k in 0 ..< 6 { fill(R(x: cx - 150 + Double(k) * 50, y: cy + 20, width: 50, height: 110), k % 2 == 0 ? "ffffff" : "a01420") }; stroke([(cx, cy - 150), (cx, cy - 190)], 5, "1a4a9a"); shape([(cx, cy - 190), (cx + 50, cy - 176), (cx, cy - 162)], b.4)
		case "chess": for y in 0 ..< 6 { for x in 0 ..< 6 { fill(R(x: cx - 150 + Double(x) * 50, y: cy - 140 + Double(y) * 50, width: 50, height: 50), (x + y) % 2 == 0 ? "3a2a1a" : "d8c090") } }; shape([(cx - 40, cy + 120), (cx - 26, cy), (cx - 34, cy - 70), (cx + 34, cy - 70), (cx + 26, cy), (cx + 40, cy + 120)], b.4); dot(cx, cy - 92, 24, b.4)
		case "fanous": dot(cx, cy, 160, b.4, 0.6); fanous(cx, cy + 10, 170, "c89a3a", "ffb040")
		case "sun": dot(cx, cy - 10, 120, b.4); for x in [-90.0, 90.0] { g.setStrokeColor(col("10304a")); g.setLineWidth(12); g.strokeEllipse(in: R(x: cx + x - 62, y: cy + 40, width: 124, height: 124)) }; stroke([(cx - 90, cy + 102), (cx - 30, cy + 10), (cx + 60, cy + 10), (cx, cy + 102), (cx - 30, cy + 10)], 11, "10304a"); stroke([(cx + 90, cy + 102), (cx + 54, cy - 26), (cx + 84, cy - 36)], 11, "10304a")
		case "roofs": dot(cx, cy - 60, 90, b.4); roofs(w, h * 0.78, 200, "3a140a"); fill(R(x: 0, y: h * 0.78, width: w, height: h * 0.22), "3a140a")
		default: for k in 0 ..< 6 { fill(R(x: 60, y: h * 0.42 + Double(k) * 44, width: w - 120 - rnd(0, 120), height: 10), b.3, 0.35) }
			for k in 0 ..< 8 { fill(R(x: 8 + Double(k) * (w - 16) / 8, y: h * 0.84, width: 2, height: h * 0.16), "888888"); g.saveGState(); g.translateBy(x: 8 + (Double(k) + 0.5) * (w - 16) / 8, y: h * 0.92); g.rotate(by: .pi / 2); say("٥٥٥ ٠١٢٣", R(x: -44, y: -9, width: 88, height: 18), b.3, bold: false); g.restoreGState() }
		}
		let text = b.5 == "text"
		say(b.0, R(x: 34, y: 34, width: w - 68, height: text ? 150 : 110), b.3, shadow: text ? nil : "00000a")
		if text { say(b.1, R(x: 44, y: 206, width: w - 88, height: 44), b.4) } else { fill(R(x: 0, y: h - 92, width: w, height: 92), b.4); say(b.1, R(x: 30, y: h - 74, width: w - 60, height: 52), b.2 == b.4 ? "ffffff" : (b.2 == "f2ead8" || b.2 == "dfe8c8" ? "ffffff" : b.2)) }
		frame(R(x: 5, y: 5, width: w - 10, height: h - 10), 3, "ffffff")
		for _ in 0 ..< 5 { let x = rnd(0, w); g.setAlpha(0.35); stroke([(x, 0), (x + rnd(-30, 30), h)], 1.2, "8a8478"); g.setAlpha(1) }     // where it was folded
	}
}

// ---- Advertisements painted on walls: flat colours, the plaster coming through
let walls: [(String, String, String, String, String, String)] = [
	("شاي الغزالة", "كوب يجمع الأحباب", "1f5a4a", "f4e2b0", "d8902a", "tea"), ("صابون الغار", "من زيت الزيتون", "e4d8a8", "2f5a2c", "8aa040", "soap"),
	("شراب الرمّان", "بارد · طازج · كل يوم", "a02030", "fff0d8", "f4b84a", "fruit"), ("دهانات قوس المطر", "لون بيتك بيدك", "2a5a9a", "ffffff", "f4c42a", "bands")]
for (i, r) in cells(0.625, 0.75, 4, 1).enumerated() {
	let b = walls[i]
	inside(r) { w, h in
		fill(R(x: 0, y: 0, width: w, height: h), b.2); frame(R(x: 14, y: 14, width: w - 28, height: h - 28), 9, b.4); frame(R(x: 30, y: 30, width: w - 60, height: h - 60), 3, b.3)
		let cx = w * 0.19, cy = h * 0.5
		switch b.5 {
		case "tea": dot(cx, cy, 150, b.4); tea(cx, cy + 4, 92)
		case "soap": round(R(x: cx - 120, y: cy - 80, width: 240, height: 160), 24, "7a9038"); round(R(x: cx - 98, y: cy - 60, width: 196, height: 120), 16, "a4b85a"); star(cx, cy, 46, "e8ecc0", 8, 0.7)
		case "fruit": dot(cx, cy + 14, 122, "c8283a"); shape([(cx - 30, cy - 96), (cx - 44, cy - 146), (cx - 14, cy - 124), (cx, cy - 154), (cx + 14, cy - 124), (cx + 44, cy - 146), (cx + 30, cy - 96)], "c8283a"); shape((0 ... 20).map { let a = Double($0) / 20 * .pi * 2; return (cx + 20 + 66 * cos(a), cy + 24 + 74 * sin(a)) }, "f8e0c0"); for k in 0 ..< 26 { let a = Double(k) * 2.4, q = 11.0 * sqrt(Double(k)); dot(cx + 20 + q * cos(a), cy + 24 + q * 1.1 * sin(a), 9, "a01024") }
		default: for (k, c) in ["c8302a", "e87a20", "f4c42a", "3a9a4a", "2a8ac0"].enumerated() { g.setStrokeColor(col(c)); g.setLineWidth(24); g.addArc(center: CGPoint(x: cx, y: cy + 90), radius: 150 - Double(k) * 24, startAngle: .pi, endAngle: 0, clockwise: false); g.strokePath() }
		}
		say(b.0, R(x: w * 0.38, y: h * 0.16, width: w * 0.55, height: h * 0.42), b.3, shadow: "101010"); say(b.1, R(x: w * 0.42, y: h * 0.68, width: w * 0.47, height: h * 0.14), b.4)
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
		say(cards[i], R(x: 24, y: 22, width: w - 48, height: h - 44), ["b81c14", "1a1a1a", "1a3a8a", "1a1a1a"][i % 4])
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
let labels = [("زيت الزيتون", "3a6a2a", "f4e8a0"), ("سمن البادية", "c8901a", "6a1a10"), ("طماطم الحقل", "c8281e", "ffffff"), ("جبن المزرعة", "2a6ab0", "ffffff"), ("زيت الزيتون", "8a6a1a", "fff4c8"), ("حلاوة طحينية", "7a3a1a", "f8dca0"), ("شاي الغزالة", "a81c14", "ffd860"), ("ملح البحر", "1a4a7a", "ffffff")]
for (i, r) in cells(0.9375, 1, 8, 2, 0, 0.5).enumerated() {
	inside(r) { w, h in
		if i < 8 {
			let b = labels[i]
			fill(R(x: 0, y: 0, width: w, height: h), b.1); frame(R(x: 6, y: 6, width: w - 12, height: h - 12), 3, b.2); dot(w * 0.5, h * 0.76, 20, b.2); star(w * 0.5, h * 0.76, 13, b.1); say(b.0, R(x: 20, y: 16, width: w - 40, height: h * 0.42), b.2)
		} else {
			fill(R(x: 0, y: 0, width: w, height: h), "e4dfd0"); say(["جريدة الساحة", "الصباح", "أخبار السوق", "الميدان"][i % 4], R(x: 40, y: 7, width: w - 80, height: 24), i % 2 == 0 ? "a01414" : "1a1a1a"); fill(R(x: 8, y: 36, width: w - 16, height: 2), "2a2a2a")
			for c in 0 ..< 3 { for l in 0 ..< 13 { if c == i % 3 && l < 6 { continue }; fill(R(x: 10 + Double(c) * (w - 14) / 3, y: 44 + Double(l) * 6.2, width: (w - 14) / 3 - 8 - (l % 5 == 4 ? rnd(10, 40) : 0), height: 2.6), "5a5850") } }
			fill(R(x: 10 + Double(i % 3) * (w - 14) / 3, y: 44, width: (w - 14) / 3 - 8, height: 34), "8a867a"); roofs(0, 0, 1, "000000")
		}
	}
}
let cloths = [("تخفيضات الموسم · أسعار لا تفوّت", "f0ece0", "b81c14", "14408a"), ("أهلاً وسهلاً بزوّار السوق القديم", "0f5a3a", "ffffff", "f4d04a"), ("مبارك الافتتاح", "b81c1c", "ffffff", "ffd84a"), ("معرض الحرف اليدوية · من الأربعاء إلى السبت", "f4e8c0", "3a2410", "b8602a")]
for (i, r) in cells(0.9375, 1, 2, 2, 0.5, 1).enumerated() {
	let b = cloths[i]
	inside(r) { w, h in fill(R(x: 0, y: 0, width: w, height: h), b.1); fill(R(x: 0, y: 8, width: w, height: 5), b.3); fill(R(x: 0, y: h - 13, width: w, height: 5), b.3); say(b.0, R(x: 70, y: 24, width: w - 140, height: h - 50), b.2) }
}

let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(out, g.makeImage()!, nil)
print(CGImageDestinationFinalize(out) ? "print sheet: \(args[2])" : "NOT written")

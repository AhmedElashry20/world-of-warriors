// Draws what is written in the modern districts: the shops' names as cut-out letters lit from within, and the pictures that
// go round on the LED screens. macOS sets the Arabic letters (CoreText); the fonts are the game's own and the sign writers'
// (Tools/streets/fonts, Open Font Licence), the photographs Tools/streets/photos (whose each is: SOURCES.csv beside them).
// Every shop and everything advertised here is made up.
// The sheet, 4096 a side, from the top left: 16 rows of 8 names, 512 x 128 each, on nothing; from 2048 down 8 upright
// adverts, 512 x 1024; from 3072 down 2 rows of 4 wide ones, 1024 x 512 (Shaders/WowSigns.ush reads it by the same numbers).
// Usage: swift signs.swift <the game's fonts> <the sign writers' fonts> <the photographs> <out.png>
import CoreGraphics
import CoreText
import Foundation
import ImageIO

let args = CommandLine.arguments
let side = 4096.0
let g = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
g.translateBy(x: 0, y: side)
g.scaleBy(x: 1, y: -1)
typealias R = CGRect
for f in ["IBMPlexSansArabic-Bold.ttf", "IBMPlexSansArabic-Regular.ttf"] { CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: args[1] + "/" + f) as CFURL, .process, nil) }
enum Hand: String { case bold = "IBMPlexSansArabic-Bold", light = "IBMPlexSansArabic-Regular", kufi = "ReemKufi.ttf", lalezar = "Lalezar-Regular.ttf", amiri = "Amiri-Bold.ttf", ruqaa = "ArefRuqaa-Bold.ttf" }
var hands: [String: CTFontDescriptor] = [:]
func font(_ h: Hand, _ size: Double) -> CTFont {
	if h == .bold || h == .light { return CTFontCreateWithName(h.rawValue as CFString, size, nil) }
	if hands[h.rawValue] == nil {
		guard let d = (CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: args[2] + "/" + h.rawValue) as CFURL) as? [CTFontDescriptor])?.first else { fatalError("no font \(h.rawValue)") }
		hands[h.rawValue] = d
	}
	return CTFontCreateWithFontDescriptor(hands[h.rawValue]!, size, nil)
}
func col(_ hex: String, _ a: Double = 1) -> CGColor {
	let v = UInt32(hex, radix: 16)!
	return CGColor(srgbRed: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255, alpha: a)
}
func fill(_ r: R, _ c: String, _ a: Double = 1) { g.setFillColor(col(c, a)); g.fill(r) }
/// Words as large as fit `r`, against its right side (`side` 1), its middle (0.5) or its left.
func say(_ s: String, _ r: R, _ c: String, _ h: Hand, side: Double = 0.5) {
	let line = { (size: Double) in CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, [kCTFontAttributeName: font(h, size), kCTForegroundColorAttributeName: col(c)] as CFDictionary)!) }
	let b = CTLineGetBoundsWithOptions(line(100), .useGlyphPathBounds)
	let k = min(r.width / max(1, b.width), r.height / max(1, b.height))
	g.saveGState()
	g.translateBy(x: r.minX + (r.width - b.width * k) * side - b.minX * k, y: r.midY + b.midY * k)
	g.scaleBy(x: 1, y: -1)
	g.textMatrix = .identity
	g.textPosition = .zero
	CTLineDraw(line(100 * k), g)
	g.restoreGState()
}
func photo(_ name: String, _ r: R, _ at: Double = 0.5) {
	guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[3] + "/" + name + ".jpg") as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { fatalError("no photograph \(name)") }
	let k = max(r.width / Double(i.width), r.height / Double(i.height)), w = Double(i.width) * k, h = Double(i.height) * k
	g.saveGState()
	g.clip(to: r)
	g.translateBy(x: 0, y: r.minY + r.maxY)
	g.scaleBy(x: 1, y: -1)
	g.interpolationQuality = .high
	g.draw(i, in: R(x: r.minX - (w - r.width) * at, y: r.minY - (h - r.height) * 0.5, width: w, height: h))
	g.restoreGState()
}
/// One colour thinning from `a` to `b` of its strength, from the top of `r` to its foot.
func veil(_ r: R, _ c: String, _ a: Double, _ b: Double) {
	let n = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [col(c, a), col(c, b)] as CFArray, locations: [0, 1])!
	g.saveGState()
	g.clip(to: r)
	g.drawLinearGradient(n, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX, y: r.maxY), options: [])
	g.restoreGState()
}

// ---- The shops: a name, its hand, its light's colour.
let names = """
مقهى السيف|عطور الياسمين|صيدلية الشفاء|مخبز القمح|مطعم الديوانية|مجوهرات اللؤلؤ|أزياء مدى|بقالة الحي
إلكترونيات نبض|نظارات رؤية|حلويات الشهد|عصائر الواحة|مكتبة المدار|زهور الندى|ساعات الزمن|أحذية خطوة
حقائب السفر|مقهى غيمة|قهوة وهيل|شاي الكرك|برغر النار|مشويات الجمر|سوشي الموج|بيتزا الفرن
آيس كريم ثلج|صالون أناقة|حلاقة الذوق|نادي اللياقة|سبا السكينة|صرافة الميناء|هواتف المدى|ألعاب الأطفال
مفروشات بيتنا|مطبخ الدار|سجاد الشرق|تحف المرجان|هدايا الذكرى|خياطة الوجيه|عبايات ليل|أقمشة الحرير
رياضة الميدان|دراجات المسار|كتب وقهوة|تصوير اللحظة|مركز الأعمال|عقارات الواجهة|تأجير السيارات|مغسلة النقاء
بصريات المدينة|عيادة الابتسامة|مختبر الصحة|حضانة الفراشة|محمصة البن|تمور النخيل|مندي الوادي|شاورما الركن
فطائر الصباح|أسماك المرسى|خضار المزرعة|عسل الجبل|بهارات السوق|سينما الأفق|معرض الفن|ركن الشوكولاتة
""".split(separator: "\n").flatMap { $0.split(separator: "|").map(String.init) }
let lights = ["fff4e2", "ffffff", "ffe2b0", "ffffff", "8fe0ff", "ffd0a0", "a8f0c0", "ff9aa8"]
let writers: [Hand] = [.bold, .kufi, .light, .lalezar, .bold, .amiri, .kufi, .ruqaa]
for k in 0..<128 {
	let r = R(x: Double(k % 8) * 512, y: Double(k / 8) * 128, width: 512, height: 128)
	let round = k / 64
	g.saveGState()
	g.clip(to: r)
	say(names[k % 64], r.insetBy(dx: 22, dy: 20), lights[(k * 5 + round * 3 + k / 8) % 8], writers[(k * 3 + round * 5 + k / 8) % 8])
	g.restoreGState()
}

// ---- The screens. (The photograph, what is said, what is said small, the veil's colour.)
let upright: [(String, String, String, String)] = [
	("coffee", "صباحك قهوة", "محمصة البن", "1a0d06"), ("phone", "العالم بين يديك", "هواتف المدى", "0a1220"), ("glasses", "انظر بوضوح", "نظارات رؤية", "101010"), ("juice", "طازج كل يوم", "عصائر الواحة", "2a1000"),
	("travel", "سافر أبعد", "رحلات يومية", "06203a"), ("oud", "ليالي العود", "كل خميس على البحيرة", "180c04"), ("dates", "من مزارعنا إليك", "تمور النخيل", "160a02"), ("berries", "حلاوة الموسم", "حلويات الشهد", "24040c"),
]
let wide: [(String, String, String, String)] = [
	("sea", "صيفك على الشاطئ", "احجز الآن", "03243a"), ("desert", "رحلات الصحراء", "انطلق مع الغروب", "2a1404"), ("race", "سباق المدينة", "الجمعة القادمة", "101014"), ("stadium", "ليلة النهائي", "شاهدها على الشاشة الكبرى", "04140a"),
	("candy", "مهرجان الحلوى", "للصغار والكبار", "280618"), ("fair", "افتتاح مدينة الألعاب", "كل يوم حتى منتصف الليل", "0a0a28"), ("oldcity", "اكتشف المدن القديمة", "جولات بصحبة مرشد", "1c1006"), ("calligraphy", "معرض الخط العربي", "الدخول مجاني", "0c0c0c"),
]
for (k, a) in upright.enumerated() {
	let r = R(x: Double(k) * 512, y: 2048, width: 512, height: 1024)
	photo(a.0, r, k == 1 ? 0.6 : 0.5)
	veil(R(x: r.minX, y: r.minY, width: 512, height: 430), a.3, 0.88, 0)
	veil(R(x: r.minX, y: r.maxY - 260, width: 512, height: 260), a.3, 0, 0.9)
	say(a.1, R(x: r.minX + 44, y: r.minY + 70, width: 424, height: 130), "ffffff", k % 3 == 0 ? .kufi : k % 3 == 1 ? .bold : .lalezar)
	say(a.2, R(x: r.minX + 90, y: r.maxY - 118, width: 332, height: 56), "ffffff", .light)
	fill(R(x: r.midX - 46, y: r.maxY - 146, width: 92, height: 5), "ffffff", 0.85)
}
for (k, a) in wide.enumerated() {
	let r = R(x: Double(k % 4) * 1024, y: 3072 + Double(k / 4) * 512, width: 1024, height: 512)
	photo(a.0, r)
	veil(R(x: r.minX, y: r.minY + 180, width: 1024, height: 332), a.3, 0, 0.92)
	say(a.1, R(x: r.minX + 90, y: r.minY + 300, width: 860, height: 108), "ffffff", k % 3 == 0 ? .bold : k % 3 == 1 ? .lalezar : .kufi, side: 1)
	say(a.2, R(x: r.minX + 90, y: r.minY + 432, width: 860, height: 40), "ffffff", .light, side: 1)
}

guard let image = g.makeImage(), let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[4]) as CFURL, "public.png" as CFString, 1, nil) else { fatalError("no picture") }
CGImageDestinationAddImage(out, image, nil)
guard CGImageDestinationFinalize(out) else { fatalError("not written: \(args[4])") }

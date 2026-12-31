// The sheet of labels for what the shops sell (Tools/streets/indoors.py), 16 by 16: packets, tins, bottles, books' spines and
// covers, telephones, medicines. Every name is made up. What it draws with is print_sheet.swift's own first half:
// Tools/make_indoors.py puts the two together, and gives the sheet's path in the place of the printed sheet's.
let packets: [(String, String)] = [("شاي أحمر", "tea"), ("شاي بالنعناع", "tea"), ("قهوة محمّصة", "coffee"), ("قهوة وهيل", "coffee"), ("تمور فاخرة", "dates"), ("عصير برتقال", "juice"), ("صابون الزيتون", "soap"), ("زيت زيتون", "olives"),
	("صلصة طماطم", "tomato"), ("لوز محمّص", "almonds"), ("حلوى الفواكه", "candy"), ("توت مجفّف", "berries"), ("جبنة بيضاء", "cheese"), ("زيتون أخضر", "olives2"), ("ملح البحر", "sea"), ("مشكّل الفواكه", "fruit"),
	("بسكويت بالتمر", "dates"), ("كعك بالسمسم", "almonds"), ("حليب مجفّف", "cheese"), ("مربّى التوت", "berries"), ("مسحوق الغسيل", "soap"), ("رز طويل الحبة", "grocery"), ("عدس مجروش", "grocery"), ("خضار مجمّدة", "plants")]
let makers = ["النخلة", "الواحة", "الريف", "السنابل", "الديرة", "الفجر", "الينبوع", "البستان", "الصفوة", "الزهور", "الوادي", "المنارة"]
let inks: [(String, String, String)] = [("b8241c", "f6e2a8", "ffffff"), ("0f5a3c", "f0d87a", "ffffff"), ("173f7a", "e8b830", "ffffff"), ("e0a018", "7a1a12", "3a1408"), ("f2ead6", "a81c18", "2a2420"), ("5a1c4a", "e8c060", "ffffff"), ("d85a18", "fff0c0", "ffffff"), ("1c7a80", "f4e4b0", "ffffff"), ("eef2f4", "1a5aa0", "16324e"), ("7a9a28", "fff6d0", "20300a")]
fill(R(x: 0, y: 0, width: side, height: side), "d8d2c4")
let squares = cells(0, 1, 16, 16)
func small(_ r: R, _ n: Int, _ c: String, _ a: Double = 0.7) { for k in 0 ..< n { fill(R(x: r.minX, y: r.minY + r.height * Double(k) / Double(n), width: r.width * rnd(0.55, 1), height: max(1.2, r.height / Double(n) * 0.36)), c, a) } }
func bars(_ r: R) { fill(r, "ffffff"); var x = r.minX + 3; while x < r.maxX - 4 { let w = rnd(0.8, 2.6); fill(R(x: x, y: r.minY + 3, width: w, height: r.height - 6), "141414"); x += w + rnd(1, 2.6) } }
/// A packet's front, of one of five settings.
func packet(_ i: Int, _ w: Double, _ h: Double) {
	let p = packets[i % packets.count], k = inks[(i * 7 + i / packets.count * 3) % inks.count], maker = makers[(i * 5) % makers.count]
	fill(R(x: 0, y: 0, width: w, height: h), k.0)
	switch (i * 3 + i / 16) % 5 {
	case 0:
		photo(p.1, R(x: 0, y: h * 0.46, width: w, height: h * 0.54), edge: ramp(1.0, 0.72, down: true)); fill(R(x: 0, y: 0, width: w, height: h * 0.05), k.1)
		say(maker, R(x: w * 0.3, y: h * 0.09, width: w * 0.4, height: h * 0.09), k.1); say(p.0, R(x: w * 0.08, y: h * 0.21, width: w * 0.84, height: h * 0.2), k.2, hand: .lalezar)
	case 1:
		photo(p.1, R(x: w * 0.09, y: h * 0.3, width: w * 0.82, height: h * 0.44)); frame(R(x: w * 0.09, y: h * 0.3, width: w * 0.82, height: h * 0.44), 4, k.1)
		say(p.0, R(x: w * 0.1, y: h * 0.07, width: w * 0.8, height: h * 0.18), k.1, hand: .rakkas); round(R(x: w * 0.25, y: h * 0.8, width: w * 0.5, height: h * 0.13), 14, k.1); say(maker, R(x: w * 0.31, y: h * 0.825, width: w * 0.38, height: h * 0.08), k.0)
	case 2:
		dot(w * 0.5, h * 0.6, w * 0.4, k.1); g.saveGState(); g.addEllipse(in: R(x: w * 0.13, y: h * 0.6 - w * 0.37, width: w * 0.74, height: w * 0.74)); g.clip(); photo(p.1, R(x: w * 0.13, y: h * 0.6 - w * 0.37, width: w * 0.74, height: w * 0.74)); g.restoreGState()
		fill(R(x: 0, y: h * 0.04, width: w, height: h * 0.18), k.1); say(p.0, R(x: w * 0.07, y: h * 0.065, width: w * 0.86, height: h * 0.13), k.0, hand: .lalezar); say(maker, R(x: w * 0.05, y: h * 0.89, width: w * 0.3, height: h * 0.07), k.2)
	case 3:
		photo(p.1, R(x: 0, y: 0, width: w, height: h)); shape([(0, h * 0.52), (w, h * 0.38), (w, h * 0.8), (0, h * 0.86)], k.0); stroke([(0, h * 0.52), (w, h * 0.38)], 6, k.1); stroke([(0, h * 0.86), (w, h * 0.8)], 6, k.1)
		say(p.0, R(x: w * 0.1, y: h * 0.52, width: w * 0.8, height: h * 0.18), k.2, hand: .lalezar); round(R(x: w * 0.06, y: h * 0.05, width: w * 0.36, height: h * 0.13), 8, k.1); say(maker, R(x: w * 0.1, y: h * 0.075, width: w * 0.28, height: h * 0.08), k.0)
	default:
		for q in stride(from: 0.0, to: w, by: w / 8) { fill(R(x: q, y: 0, width: w / 16, height: h), k.1, 0.35) }
		round(R(x: w * 0.1, y: h * 0.12, width: w * 0.8, height: h * 0.44), 26, k.0); frame(R(x: w * 0.1, y: h * 0.12, width: w * 0.8, height: h * 0.44), 5, k.1, 26); say(maker, R(x: w * 0.32, y: h * 0.16, width: w * 0.36, height: h * 0.09), k.1); say(p.0, R(x: w * 0.17, y: h * 0.29, width: w * 0.66, height: h * 0.2), k.2, hand: .rakkas)
		photo(p.1, R(x: w * 0.18, y: h * 0.62, width: w * 0.64, height: h * 0.32)); frame(R(x: w * 0.18, y: h * 0.62, width: w * 0.64, height: h * 0.32), 3, k.1)
	}
	if i % 3 == 0 { shape((0 ..< 24).map { a in let q = Double(a) * .pi / 12, e = a % 2 == 0 ? w * 0.13 : w * 0.105; return (w * 0.84 + e * cos(q), h * 0.88 + e * sin(q)) }, "f4d020"); say("جديد", R(x: w * 0.765, y: h * 0.85, width: w * 0.15, height: h * 0.06), "a01410") }
}
let titles = ["ديوان الشعر", "تاريخ المدن", "رحلات", "حكايات الجدّة", "علم النجوم", "الخط العربي", "فن الطبخ", "البحر", "القاموس", "حدائق", "الصحراء", "الطب القديم", "نوادر", "العمارة", "الموسيقى", "الخيل"]
let shelves: [(String, String)] = [("5a1a18", "d8b45a"), ("1a3050", "d8c08a"), ("20482e", "e0c878"), ("3a2416", "e0b860"), ("6a4a1a", "f4e4b8"), ("2a2a30", "c8a050"), ("e4d8bc", "7a2018"), ("7a2a40", "f0d8a0"), ("1c5a5e", "f0e4c0"), ("b8562a", "fbeecb")]
let cures = [("مسكّن للألم", "1a7aa8"), ("شراب السعال", "b8402a"), ("فيتامين ج", "e08a18"), ("مرهم للجلد", "1c8a5a"), ("قطرة للعين", "3a5ab0"), ("لاصق للجروح", "c83a3a"), ("معقّم اليدين", "2a9a8a"), ("أقراص للحلق", "8a4a9a")]
for (i, r) in squares.enumerated() {
	inside(r) { w, h in
		switch i {
		case 0 ..< 64: packet(i, w, h)
		case 64 ..< 96:
			// A tin's paper: its front in the middle, the maker's small print at the seam.
			let p = packets[(i * 5) % packets.count], k = inks[(i * 3) % inks.count]
			fill(R(x: 0, y: 0, width: w, height: h), k.0); fill(R(x: 0, y: h * 0.06, width: w, height: h * 0.035), k.1); fill(R(x: 0, y: h * 0.905, width: w, height: h * 0.035), k.1)
			g.saveGState(); g.addEllipse(in: R(x: w * 0.24, y: h * 0.4, width: w * 0.52, height: h * 0.46)); g.clip(); photo(p.1, R(x: w * 0.24, y: h * 0.4, width: w * 0.52, height: h * 0.46)); g.restoreGState()
			say(p.0, R(x: w * 0.17, y: h * 0.14, width: w * 0.66, height: h * 0.21), k.2, hand: i % 2 == 0 ? .lalezar : .rakkas); small(R(x: w * 0.02, y: h * 0.2, width: w * 0.12, height: h * 0.6), 12, k.2); small(R(x: w * 0.86, y: h * 0.2, width: w * 0.12, height: h * 0.3), 6, k.2); bars(R(x: w * 0.87, y: h * 0.58, width: w * 0.1, height: h * 0.24))
		case 96 ..< 128:
			let p = packets[[5, 7, 8, 15, 19, 14, 5, 15][i % 8]], k = inks[(i * 7 + 1) % inks.count]
			fill(R(x: 0, y: 0, width: w, height: h), k.2 == "ffffff" ? "f6f0e0" : k.0); fill(R(x: 0, y: 0, width: w, height: h * 0.3), k.0); photo(p.1, R(x: 0, y: h * 0.52, width: w, height: h * 0.48), edge: ramp(1.0, 0.6, down: true)); say(makers[i % makers.count], R(x: w * 0.12, y: h * 0.05, width: w * 0.76, height: h * 0.2), k.1, hand: .lalezar)
			say(p.0, R(x: w * 0.15, y: h * 0.34, width: w * 0.7, height: h * 0.14), k.2 == "ffffff" ? k.0 : k.2); frame(R(x: 3, y: 3, width: w - 6, height: h - 6), 5, k.1)
		case 128 ..< 160:
			// A spine, lying down: the shelf stands it up (five times as high as it is wide, so its letters are drawn wide).
			let k = shelves[(i * 7) % shelves.count]
			melt(R(x: 0, y: 0, width: w, height: h), blend(k.0, "000000", 0.35), k.0); fill(R(x: 0, y: h * 0.3, width: w, height: h * 0.7), k.0); melt(R(x: 0, y: h * 0.7, width: w, height: h * 0.3), k.0, blend(k.0, "000000", 0.4))
			for x in [0.05, 0.075, 0.2, 0.8, 0.925, 0.95] { fill(R(x: w * x, y: 0, width: w * 0.008, height: h), k.1) }
			say(titles[i % titles.count], R(x: w * 0.25, y: h * 0.16, width: w * 0.5, height: h * 0.68), k.1, hand: i % 3 == 0 ? .amiri : .kufi); dot(w * 0.14, h * 0.5, h * 0.05, k.1); dot(w * 0.865, h * 0.5, h * 0.05, k.1)
		case 160 ..< 192:
			let k = shelves[(i * 3) % shelves.count]
			fill(R(x: 0, y: 0, width: w, height: h), k.0)
			if i % 3 != 0 { photo(["oldcity", "desert", "sea", "calligraphy", "heritage", "oud", "chess", "plants", "travel", "lantern"][i % 10], R(x: w * 0.08, y: h * 0.4, width: w * 0.84, height: h * 0.5)); frame(R(x: w * 0.08, y: h * 0.4, width: w * 0.84, height: h * 0.5), 3, k.1); say(titles[(i * 5) % titles.count], R(x: w * 0.12, y: h * 0.1, width: w * 0.76, height: h * 0.22), k.1, hand: .amiri) }
			else { frame(R(x: w * 0.07, y: h * 0.05, width: w * 0.86, height: h * 0.9), 4, k.1); frame(R(x: w * 0.1, y: h * 0.075, width: w * 0.8, height: h * 0.85), 2, k.1); star(w * 0.5, h * 0.62, w * 0.2, k.1); star(w * 0.5, h * 0.62, w * 0.15, k.0); say(titles[(i * 5) % titles.count], R(x: w * 0.17, y: h * 0.17, width: w * 0.66, height: h * 0.2), k.1, hand: .amiri) }
		case 192 ..< 208:
			// A telephone's screen: a picture, the hour, its small signs.
			photo(["sea", "desert", "oldcity", "fair", "lantern", "plants", "stadium", "travel"][i % 8], R(x: 0, y: 0, width: w, height: h), zoom: 1.1); fill(R(x: 0, y: 0, width: w, height: h), "101830", 0.18)
			say(["١٠:٢٤", "٠٩:٤١", "٠٧:٣٠", "١٢:١٥"][i % 4], R(x: w * 0.2, y: h * 0.13, width: w * 0.6, height: h * 0.13), "ffffff")
			for y in 0 ..< 2 { for x in 0 ..< 4 { round(R(x: w * (0.09 + 0.215 * Double(x)), y: h * (0.66 + 0.14 * Double(y)), width: w * 0.17, height: h * 0.1), 12, ["e84a3a", "3a8ae0", "3ac070", "f0a828", "8a5ad0", "f4f4f4", "30b0c0", "e060a0"][(x + y * 4 + i) % 8]) } }
		case 208 ..< 224:
			// A case for one, with the hole for its eye.
			let k = [("e8485a", "ffd0c8"), ("20242c", "5a6478"), ("2a6ad0", "a8d8ff"), ("f0c040", "fff4c0"), ("7a4ab0", "f0a8d8"), ("1c8a70", "c0f0d8"), ("f4ece0", "c8a878"), ("d86a28", "ffe0b0")][i % 8]
			melt(R(x: 0, y: 0, width: w, height: h), k.0, blend(k.0, k.1, 0.6)); if i % 3 == 0 { for q in 0 ..< 5 { star(w * (0.2 + 0.15 * Double(q)), h * (0.42 + 0.11 * Double(q % 3)), w * 0.07, k.1) } } else if i % 3 == 1 { for q in 0 ..< 9 { fill(R(x: 0, y: h * (0.32 + 0.07 * Double(q)), width: w, height: h * 0.025), k.1, 0.7) } }
			round(R(x: w * 0.1, y: h * 0.05, width: w * 0.36, height: h * 0.2), 16, "0c0d10"); dot(w * 0.21, h * 0.11, w * 0.055, "2c3440"); dot(w * 0.35, h * 0.19, w * 0.055, "2c3440")
		default:
			let c = cures[i % 8]
			fill(R(x: 0, y: 0, width: w, height: h), i % 5 == 0 ? "e8f2ee" : "fafaf6")
			if i % 2 == 0 { fill(R(x: 0, y: h * 0.62, width: w, height: h * 0.16), c.1); fill(R(x: 0, y: h * 0.8, width: w, height: h * 0.03), c.1) } else { shape([(0, 0), (w * 0.34, 0), (w * 0.16, h), (0, h)], c.1) }
			say(c.0, R(x: w * (i % 2 == 0 ? 0.1 : 0.36), y: h * 0.16, width: w * (i % 2 == 0 ? 0.8 : 0.58), height: h * 0.2), "1c2a34"); small(R(x: w * (i % 2 == 0 ? 0.1 : 0.4), y: h * 0.42, width: w * 0.5, height: h * 0.14), 3, "5a6670"); bars(R(x: w * 0.7, y: h * 0.86, width: w * 0.24, height: h * 0.1))
			fill(R(x: w * 0.8, y: h * 0.45, width: w * 0.12, height: h * 0.04), c.1); fill(R(x: w * 0.84, y: h * 0.41, width: w * 0.04, height: h * 0.12), c.1)
		}
	}
}
let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[4]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(out, print_.makeImage()!, nil)
print(CGImageDestinationFinalize(out) ? "goods sheet: \(args[4])" : "NOT written")

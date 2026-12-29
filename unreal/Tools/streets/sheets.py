"""Where each picture lies on the printed sheets (print_sheet.swift and make_streets.py draw them by the same
numbers): (left, top, right, bottom), 0 to 1. `print`: boards, cards, posters, plates. `carpet`: carpets and kilims."""


def cells(x0, y0, x1, y1, across, down, gap=0.0006):
    """A block of the sheet cut into equal pictures."""
    w, h = (x1 - x0) / across, (y1 - y0) / down
    return [(x0 + i * w + gap, y0 + j * h + gap, x0 + (i + 1) * w - gap, y0 + (j + 1) * h - gap) for j in range(down) for i in range(across)]


# The printed sheet: 4096 x 4096.
BOARDS = cells(0.0, 0.0, 1.0, 0.375, 4, 12)           # 48 shop boards, 1024 x 128
POSTERS = cells(0.0, 0.375, 1.0, 0.625, 8, 2)         # 16 posters, 512 x 512 (shown taller than wide)
ADVERTS = cells(0.0, 0.625, 1.0, 0.75, 4, 1)          # 4 painted walls, 1024 x 512
PLATES = cells(0.0, 0.75, 1.0, 0.875, 8, 4)           # 32 street plates, 512 x 128
CARDS = cells(0.0, 0.875, 0.5, 0.9375, 8, 2)          # 16 price cards, 256 x 128
NUMBERS = cells(0.5, 0.875, 1.0, 0.9375, 16, 2)       # 32 house numbers, 128 x 128
PAPERS = cells(0.0, 0.9375, 0.5, 1.0, 8, 2)           # 8 labels, 8 newspapers, 256 x 128
BANNERS = cells(0.5, 0.9375, 1.0, 1.0, 2, 2)          # 4 cloth banners, 1024 x 128

# The carpets' sheet: 2048 x 2048, twelve of them.
CARPETS = cells(0.0, 0.0, 1.0, 1.0, 4, 3, 0.001)

# Whose name each plate carries: (district, what the map data calls the street, begins with; a bar between two ways it is written). Two for each district.
STREETS = (
    ("cairo", "Al Moez Ldin"), ("cairo", "Gawhar"), ("damascus", "Souq al-Hamid"), ("damascus", "Souq M"),
    ("beirut", "Rue Weygand"), ("beirut", "Emir B|Rue Emir B"), ("riyadh", "Al Thumeiri"), ("riyadh", "Imam Turki|Al Imam Turkey"),
    ("jeddah", "Souk Al Alawi"), ("jeddah", "Qabil"), ("dubai", "Al Fahidi"), ("dubai", "Al Hisn"),
    ("deira", "Gold Souk"), ("deira", "Al Souk Al Kabeer"), ("abudhabi", "Hamdan"), ("abudhabi", "Al Hisn"),
    ("riyadh_olaya", "King Fah"), ("riyadh_olaya", "Al Olaya"), ("jeddah_hamra", "Al Hamra"), ("jeddah_hamra", "Al Andalus"),
    ("cairo_downtown", "Talaat Harb"), ("cairo_downtown", "Kasr El Nil"), ("khartoum", "Al Baladiya"), ("khartoum", "Zubeir"),
    ("amman", "Al Hashimi|Al-Hashimi"), ("amman", "King Faisal"), ("tripoli", "Al-Hara"), ("tripoli", "Dargout"),
    ("algiers", "Arbadji"), ("algiers", "Ahmed Bouz"), ("baghdad", "Rasheed|Al Rasheed"), ("baghdad", "Mutanabbi"))

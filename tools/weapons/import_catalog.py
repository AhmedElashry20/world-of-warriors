#!/usr/bin/env python3
"""The owner's weapon list (a spreadsheet of 100 weapons) into the game's catalog:

    python3 -I tools/weapons/import_catalog.py <list.xlsx> data/weapons/catalog.json

Each row: number, name in the game (Arabic), code, category, the real kind it is like (a note for
us only, never shown: no maker names in the game), damage, range (m), rounds a minute, magazine,
reload (s), handling (of 100), damage a second (worked out), the level that opens it, and the
free pack suggested for its model. The English name comes from EN_NAMES below; the model from
MODEL_FOR (the nearest realistic one we have, else "" until one is found). Needs openpyxl.
"""
import json
import sys

import openpyxl

CATEGORIES = {
    "بندقية هجومية": "assault_rifle", "رشاش صغير": "smg", "قناصة": "sniper", "بندقية رامي (DMR)": "dmr",
    "شوتجن": "shotgun", "رشاش خفيف (LMG)": "lmg", "مسدس": "pistol", "قاذف": "launcher",
    "سلاح أبيض": "melee", "قنابل ومرميات": "throwable",
}

# The nearest realistic model we have for each kind: the Classic Weapons Pack's (see
# scenes/range/classic_gun.gd), "carbine" (the rifle), or Guns & Explosives' (assets/weapons/
# explosives/); "" none yet.
MODEL_FOR = [
    ("AK", "AK47"), ("M4", "carbine"), ("كاربين", "carbine"), ("رشقات", "carbine"), ("بولباب", "carbine"),
    ("G3", "M14"), ("M14", "M14"), ("Mini14", "M14"), ("SKS", "M14"), ("SVD", "M14"),
    ("MP5", "MP5"), ("Mac10", "Mac10"), ("UZI", "Mac10"), ("Vector", "MP5"), ("P90", "MP5"), ("طبي", "MP5"),
    ("M700", "M700"), ("AWM", "M700"), ("نصف آلية", "M700"), ("عيار 50", "M700"),
    ("1911", "1911"), ("Glock", "1911"), ("ديزرت", "1911"), ("ريفولفر", "1911"), ("Tec9", "Tec9"),
    ("شوتجن", "Shotgun"),
    # Guns & Explosives (3dmodelscc0, CC0): the throwables and placed charges.
    ("شظايا", "FragGrenade"), ("دخان", "Smoke_Grenade"), ("غاز", "Smoke_Grenade"), ("ضوئية", "Flashbang"),
    ("حارقة", "Molotv_Cocktail"), ("لاصقة", "C4"), ("لغم", "AT_MINE"), ("إشارة", "Flare_Gun"),
]

EN_NAMES = {
    "صقر": "Falcon", "نمر": "Tiger", "رعد": "Thunder", "عاصفة": "Storm", "فهد": "Cheetah", "ذئب": "Wolf",
    "برق": "Lightning", "إعصار": "Hurricane", "سيف الصحراء": "Desert Sword", "الحارس": "The Guard",
    "الكاسر": "The Breaker", "الشاهين": "Peregrine", "الجبل": "The Mountain", "الوادي": "The Valley",
    "النسر": "The Eagle", "الفارس": "The Knight", "الليث": "The Lion", "العقرب": "The Scorpion",
    "زنبور": "Hornet", "دبور": "Wasp", "نحلة": "Bee", "شبح": "Ghost", "ظل": "Shadow", "سهم": "Arrow",
    "ومضة": "Flash", "رصاصة": "Bullet", "قط": "Cat", "ثعلب": "Fox", "نمس": "Mongoose", "سرعوف": "Mantis",
    "شرارة": "Spark", "دوامة": "Whirl", "الصياد": "The Hunter", "عين الصقر": "Hawkeye", "الأفق": "Horizon",
    "الشاهق": "The Summit", "الصمت": "Silence", "النجم": "The Star", "القمة": "The Peak", "الغراب": "The Raven",
    "المرصد": "The Watchtower", "الكوبرا": "Cobra", "الرامي": "The Marksman", "الحكم": "The Judge",
    "الدقيق": "The Precise", "الرمح": "The Lance", "المسطرة": "The Ruler", "الفيصل": "The Decider",
    "المهند": "The Blade", "البتار": "The Cleaver", "الزلزال": "Earthquake", "المدفع": "The Cannon",
    "الهادر": "The Roarer", "الصاعقة": "Thunderbolt", "الكسار": "The Smasher", "البركان": "Volcano",
    "الجرار": "The Hauler", "الطوفان": "The Flood", "الضربة": "The Strike", "الهدام": "The Wrecker",
    "الجدار": "The Wall", "الدبابة": "The Tank", "المطر": "The Rain", "الحصن": "The Fort",
    "العملاق": "The Giant", "الطاحونة": "The Mill", "السيل": "The Torrent", "الجرف": "The Cliff",
    "الرفيق": "The Companion", "الخنجر": "The Dagger", "الوفي": "The Loyal", "الصغير": "The Little One",
    "الحامي": "The Protector", "الكف": "The Palm", "الأمين": "The Faithful", "الدرع": "The Shield",
    "الحاسم": "The Decisive", "الطلقة": "The Shot", "الثابت": "The Steady", "الزائر": "The Visitor",
    "الجحيم": "Inferno", "الصاروخ": "The Rocket", "القاذف": "The Launcher", "المنجنيق": "Catapult",
    "سكين قتال": "Combat knife", "خنجر": "Dagger", "ساطور": "Cleaver", "فأس": "Axe", "مطرقة": "Hammer",
    "سيف": "Sword", "عصا قتال": "Fighting stick", "رمح": "Spear", "قنبلة شظايا": "Frag grenade",
    "قنبلة دخان": "Smoke grenade", "قنبلة صاعقة": "Stun grenade", "مولوتوف": "Fire bottle",
    "قنبلة لاصقة": "Sticky grenade", "قنبلة غاز": "Gas grenade", "لغم أرضي": "Land mine",
    "قنبلة إشارة": "Air-support flare",
}


def model_for(kind):
    for key, model in MODEL_FOR:
        if key in kind:
            return model
    return ""


def main():
    src, out = sys.argv[1], sys.argv[2]
    ws = openpyxl.load_workbook(src, data_only=True, read_only=True).worksheets[0]
    weapons = []
    for row in ws.iter_rows(min_row=2, values_only=True):
        if not isinstance(row[0], int):
            continue
        num, ar, code, cat, kind, dmg, rng, rpm, mag, reload, handling, dps, level, pack = row[:14]
        weapons.append({
            "id": code, "n": num, "ar": ar, "en": EN_NAMES.get(ar, ""), "category": CATEGORIES[cat],
            "like": kind, "damage": dmg, "range": rng, "rpm": rpm, "magazine": mag, "reload": reload,
            "handling": handling, "dps": dps, "level": level, "pack": pack, "model": model_for(kind),
        })
    json.dump({"source": "the owner's list, 2026-10-28", "weapons": weapons}, open(out, "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)
    missing = [w["ar"] for w in weapons if not w["en"]]
    print("%d weapons, %d with a model, %d without an English name %s" % (
        len(weapons), sum(1 for w in weapons if w["model"]), len(missing), missing))


if __name__ == "__main__":
    main()

"""What the shapes' parts are made of. Nearly everything solid is one Unreal material (M_Street): a corner's
colour carries, in its fourth byte, the number of its look here, and the look says which picture of the array
gives its grain, how large that lies, how it shines. So a stall of twelve stuffs is drawn as two or three."""

# The pictures of the array, in order (textures.py makes them).
LAYERS = ("wood", "metal", "rust", "weave", "hessian", "plaster", "concrete", "stone", "brick", "bark", "grains", "peel", "dirt", "tile", "sand", "paper", "blot")

# look: (picture, metres one repeat covers, roughness, how much the picture varies it, metal, how strongly the
#        picture's light and dark show, how deep its relief, how much paint has chipped off to what lies under)
LOOKS = {
    "wood": ("wood", 0.9, 0.72, 0.18, 0.0, 0.55, 0.8, 0.0),
    "paint": ("metal", 0.7, 0.42, 0.25, 0.0, 0.35, 0.35, 0.75),
    "metal": ("metal", 0.5, 0.42, 0.35, 0.85, 0.8, 0.5, 0.15),
    "rust": ("rust", 1.0, 0.86, 0.15, 0.2, 1.0, 1.0, 0.0),
    "tin": ("metal", 0.8, 0.55, 0.3, 0.45, 0.9, 0.5, 0.45),
    "brass": ("metal", 0.35, 0.3, 0.35, 0.95, 0.7, 0.4, 0.0),
    "plastic": ("metal", 0.6, 0.45, 0.2, 0.0, 0.2, 0.2, 0.0),
    "rubber": ("peel", 0.12, 0.85, 0.1, 0.0, 0.5, 0.5, 0.0),
    "leather": ("peel", 0.1, 0.55, 0.2, 0.0, 0.8, 0.8, 0.0),
    "enamel": ("metal", 0.6, 0.16, 0.12, 0.0, 0.15, 0.15, 0.3),
    "glass": ("metal", 0.8, 0.06, 0.1, 0.0, 0.1, 0.05, 0.0),
    "skin": ("peel", 0.05, 0.42, 0.2, 0.0, 0.45, 0.6, 0.0),
    "grain": ("grains", 0.16, 0.9, 0.05, 0.0, 1.0, 1.0, 0.0),
    "bread": ("dirt", 0.35, 0.85, 0.1, 0.0, 0.6, 0.5, 0.0),
    "cable": ("metal", 0.5, 0.6, 0.1, 0.0, 0.1, 0.1, 0.0),
    "sack": ("hessian", 0.45, 0.95, 0.05, 0.0, 1.0, 1.3, 0.0),
    "carpet_plain": ("weave", 0.12, 0.95, 0.05, 0.0, 1.0, 1.0, 0.0),
    "clay": ("plaster", 0.6, 0.82, 0.12, 0.0, 0.9, 0.7, 0.0),
    "plaster": ("plaster", 1.6, 0.9, 0.08, 0.0, 1.0, 1.0, 0.0),
    "wall": ("plaster", 2.0, 0.92, 0.06, 0.0, 1.0, 1.2, 0.0),
    "concrete": ("concrete", 1.5, 0.86, 0.12, 0.0, 1.0, 1.0, 0.0),
    "stone": ("stone", 1.2, 0.84, 0.14, 0.0, 1.0, 1.0, 0.0),
    "marble": ("concrete", 1.1, 0.3, 0.2, 0.0, 0.35, 0.2, 0.0),
    "brick": ("brick", 1.7, 0.9, 0.08, 0.0, 1.0, 1.2, 0.0),
    "bark": ("wood", 1.4, 0.93, 0.05, 0.0, 0.7, 1.2, 0.0),
    "reed": ("wood", 0.35, 0.85, 0.1, 0.0, 0.5, 0.7, 0.0),
    "tile": ("tile", 0.5, 0.18, 0.2, 0.0, 0.9, 1.0, 0.0),
    "mud": ("dirt", 1.1, 0.95, 0.04, 0.0, 1.0, 1.2, 0.0),
    "sand": ("sand", 1.0, 0.97, 0.02, 0.0, 1.0, 1.0, 0.0),
    "paper": ("paper", 0.4, 0.92, 0.04, 0.0, 0.7, 0.3, 0.0),
    "carton": ("paper", 0.35, 0.9, 0.05, 0.0, 1.0, 0.6, 0.0),
    "bag": ("peel", 0.5, 0.28, 0.3, 0.0, 0.5, 1.6, 0.0),
}
NUMBER = {name: i for i, name in enumerate(LOOKS)}

# The other materials, each its own: which of a shape's stuffs it draws, and the number its shader tells them by.
OTHERS = {
    "cloth": ("cloth", 0), "leaf": ("cloth", 1), "hung": ("cloth", 2),      # (hung: by its upper edge alone, so that a storm lifts it)
    "hungnew": ("cloth", 3),                                                 # (the same, for sale: neither washed nor faded yet)
    "print": ("print", 0), "sign": ("print", 1), "mural": ("mural", 2),
    "carpet": ("rug", 0), "printcloth": ("banner", 0),
    "glow": ("glow", 0), "pane": ("glow", 1), "lampglass": ("glow", 2), "ember": ("glow", 3), "roomglass": ("glow", 4),
    # What the shops behind the glass sell, and their lamps (indoors.py): a label, a lit one, and light, weak to strong.
    "goods": ("goods", 0), "goodslit": ("goods", 1), "lit1": ("goods", 2), "lit2": ("goods", 3), "lit3": ("goods", 4),
    "water": ("water", 0), "fall": ("fall", 0),
    "car": ("car", 0), "fire": ("fire", 0),
}


def material(stuff):
    """(the Unreal material's name, the number in the colour's fourth byte)."""
    return ("street", NUMBER[stuff]) if stuff in NUMBER else OTHERS[stuff] if stuff in OTHERS else (stuff, 0)

"""The character-creation rules the backend checks: the same as the game's (core/name_rules.gd,
core/attribute_rules.gd in the Godot test bed; NameRules / AttributeRules in
unreal/Source/WorldOfWarriors/Rules/WowRules). The dedicated server checks them too; the backend
checks again because it never trusts what reaches it.
"""

from __future__ import annotations

import math
import re

ATTRIBUTES = ("strength", "endurance", "agility", "reflexes", "stamina", "tactical")
SKILLS = ("melee", "marksmanship", "tactics", "fitness")
ATTRIBUTE_BASE = 5
CREATION_POINTS = 6
ATTRIBUTE_MAX_AT_CREATION = 9
SKILL_START = 50.0
# What a new character carries (Wow::NewCharacter in the rules): given once, at creation.
STARTER_SUPPLIES = {"item.dates": 3, "item.bread": 1}
NAME_MIN = 2
NAME_MAX = 16

# Arabic letters (no tatweel, no diacritics), Arabic-Indic digits, Latin letters and digits,
# space, "_" and "-"; at least one letter.
_ALLOWED = re.compile(r"^[ء-غف-ي٠-٩A-Za-z0-9 _-]+$")
_LETTER = re.compile(r"[ء-غف-يA-Za-z]")


def normalize_name(raw: str) -> str:
    return raw.strip()


def validate_name(raw: str) -> str:
    """'' when acceptable, else the localization key of the problem."""
    n = normalize_name(raw)
    if len(n) < NAME_MIN:
        return "create.err_name_short"
    if len(n) > NAME_MAX:
        return "create.err_name_long"
    if "  " in n or not _ALLOWED.match(n) or not _LETTER.search(n):
        return "create.err_name_chars"
    return ""


def validate_attributes(attrs: object) -> str:
    """'' when `attrs` is a legal creation spread, else the localization key of the problem."""
    if not isinstance(attrs, dict) or set(attrs) != set(ATTRIBUTES):
        return "create.err_attributes"
    total = 0
    for key in ATTRIBUTES:
        v = attrs[key]
        if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v) or v != int(v):
            return "create.err_attributes"
        if v < ATTRIBUTE_BASE or v > ATTRIBUTE_MAX_AT_CREATION:
            return "create.err_attributes"
        total += int(v)
    if total != ATTRIBUTE_BASE * len(ATTRIBUTES) + CREATION_POINTS:
        return "create.err_points_left"
    return ""

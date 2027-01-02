"""Brings in every weapon in its moving parts, what else the hands take up, and the player's own arms, and
fills the set the game draws them with (/Game/Weapons/WowGunSet; Player/WowGunSet.h). After
`sh unreal/Tools/export_weapons.sh` and `python3 unreal/Tools/solve_grips.py`:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_weapons.py" -AllowCommandletRendering
With a word after it ("carbine"), only the models that begin with it; with "looks", only the materials;
with "facts", only what weapon_facts.json says (where the hands go: the set's text and the weapons' sockets).
Where each model came from and its licence: docs/ASSETS.md and CREDITS.md."""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dyed  # noqa: E402
import weapon_surfaces  # noqa: E402
import scorched  # noqa: E402
import weathered  # noqa: E402

UNREAL = os.path.dirname(HERE)
REPO = os.path.dirname(UNREAL)
EXPORT = os.path.join(UNREAL, "Import", "Weapons")
HOME = "/Game/Weapons"
RAW = HOME + "/Raw"
ONLY = sys.argv[1] if len(sys.argv) > 1 else ""
MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
P = unreal.MaterialProperty
KIND = unreal.MaterialSamplerType
PACKED = unreal.TextureCompressionSettings


def say(text):
    unreal.log_warning("[weapons] " + text)


def bring(source, folder, name=None):
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=folder, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    if name:
        task.set_editor_property("destination_name", name)
    TOOLS.import_asset_tasks([task])


def texture(source, name, kind):
    """`kind`: colour, normal (green up, as Godot's), mask."""
    asset = "%s/Textures/%s" % (HOME, name)
    if not EAL.does_asset_exist(asset) or source.startswith(EXPORT):
        bring(source, HOME + "/Textures", name)
    t = unreal.load_asset(asset)
    if not t:
        unreal.log_error("[weapons] no picture " + source)
        return None
    if kind != "colour":
        t.set_editor_property("srgb", False)
        t.set_editor_property("compression_settings", PACKED.TC_NORMALMAP if kind == "normal" else PACKED.TC_MASKS)
        t.set_editor_property("flip_green_channel", kind == "normal")
    t.set_editor_property("lod_group", unreal.TextureGroup.TEXTUREGROUP_WEAPON_NORMAL_MAP if kind == "normal" else unreal.TextureGroup.TEXTUREGROUP_WEAPON)
    EAL.save_loaded_asset(t)
    return t


def fresh(name, cls, factory):
    path = "%s/Materials/%s" % (HOME, name)
    return unreal.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, HOME + "/Materials", cls, factory)


class Graph:
    """A material written node by node."""

    def __init__(self, name):
        self.m = fresh(name, unreal.Material, unreal.MaterialFactoryNew())
        self.name = name
        self.y = 0
        MEL.delete_all_material_expressions(self.m)

    def node(self, cls, **props):
        self.y += 140
        n = MEL.create_material_expression(self.m, cls, -900, self.y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def number(self, name, value):
        return self.node(unreal.MaterialExpressionScalarParameter, parameter_name=name, default_value=value)

    def colour(self, name, *value):
        return self.node(unreal.MaterialExpressionVectorParameter, parameter_name=name, default_value=unreal.LinearColor(*value))

    def picture(self, name, stand_in, kind, uv=None):
        n = self.node(unreal.MaterialExpressionTextureSampleParameter2D, parameter_name=name, texture=stand_in, sampler_type=kind)
        if uv:
            self.join(uv, "", n, "UVs")
        return n

    def join(self, a, pin, b, bpin):
        if not MEL.connect_material_expressions(a, pin, b, bpin):
            unreal.log_error("[weapons] %s: %s not joined" % (self.name, bpin))

    def tiled(self, by):
        n = self.node(unreal.MaterialExpressionMultiply)
        self.join(self.node(unreal.MaterialExpressionTextureCoordinate), "", n, "A")
        self.join(by, "", n, "B")
        return n

    def code(self, text, kind, **pins):
        inputs = []
        for name in pins:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            inputs.append(i)
        n = self.node(unreal.MaterialExpressionCustom, code=text, output_type=kind, inputs=inputs)
        for name, (from_, pin) in pins.items():
            self.join(from_, pin, n, name)
        return n

    def give(self, n, prop, pin=""):
        if not MEL.connect_material_property(n, pin, prop):
            unreal.log_error("[weapons] %s: %s not joined" % (self.name, prop))

    def done(self, *usage):
        dyed.given(self.m)
        weathered.given(self.m)
        scorched.given(self.m)
        for u in usage:
            MEL.set_base_material_usage(self.m, u, True)
        for e in MEL.recompile_material(self.m) or []:
            unreal.log_error("[weapons] %s: %s" % (self.name, e))
        EAL.save_loaded_asset(self.m)
        return self.m


F1, F3 = unreal.CustomMaterialOutputType.CMOT_FLOAT1, unreal.CustomMaterialOutputType.CMOT_FLOAT3
WHITE, FLAT = "/Engine/EngineResources/WhiteSquareTexture", "/Engine/EngineMaterials/DefaultNormal"


def weapon_master(wear, white_mask):
    """Metal, polymer, wood: its own maps, and over them what hands do to a weapon: smudges that dull and
    polish it, scratches down to the bright metal, grain where its own map is too coarse for the eye so near."""
    g = Graph("M_Weapon")
    tint = g.colour("Tint", 1, 1, 1, 1)
    colour = g.picture("ColourMap", unreal.load_asset(WHITE), KIND.SAMPLERTYPE_COLOR)
    normal = g.picture("NormalMap", unreal.load_asset(FLAT), KIND.SAMPLERTYPE_NORMAL)
    mask = g.picture("MaskMap", white_mask, KIND.SAMPLERTYPE_MASKS)
    hand = g.picture("WearMap", wear, KIND.SAMPLERTYPE_MASKS, g.tiled(g.number("WearTile", 3.0)))
    has = g.number("HasMask", 0.0)
    rough, metal, much = g.number("Rough", 0.5), g.number("Metal", 0.0), g.number("Wear", 1.0)
    # (Which of the picture's colours is which: the packs do not agree.)
    of = {n: g.colour(n + "From", *v) for n, v in (("Rough", (0, 1, 0, 0)), ("Metal", (0, 0, 1, 0)), ("Shade", (1, 0, 0, 0)))}
    # (A picture with no metal map of its own: what is grey in it is metal, what has a colour is not.)
    grey = g.number("GreyIsMetal", 0.0)
    metal_now = g.code("float m = lerp(1, dot(M, F.rgb), Has) * Metal; float3 c = C; float top = max(c.r, max(c.g, c.b)); float s = (top - min(c.r, min(c.g, c.b))) / max(top, 0.001);"
                       " return saturate(lerp(m, 1 - smoothstep(0.12, 0.35, s), Grey));", F1,
                       M=(mask, "RGB"), F=(of["Metal"], ""), Has=(has, ""), Metal=(metal, ""), C=(colour, "RGB"), Grey=(grey, ""))
    g.give(metal_now, P.MP_METALLIC)
    # The scratches show the bare metal, and only where there is metal under the finish.
    g.give(g.code("float3 c = C * T.rgb; float s = saturate(H.g * 1.4 - 0.25) * Metal * Wear * smoothstep(0.35, 0.75, H.r); return lerp(c * (0.93 + 0.14 * H.r), max(c, 0.34), s * 0.55);", F3,
                  C=(colour, "RGB"), T=(tint, ""), H=(hand, "RGB"), Metal=(metal_now, ""), Wear=(much, "")), P.MP_BASE_COLOR)
    g.give(g.code("float r = lerp(1, dot(M, F.rgb), Has) * Rough; r += ((H.r - 0.5) * 0.22 + (H.b - 0.5) * 0.10 - H.g * 0.12 * Metal) * Wear; return clamp(r, 0.16, 0.98);", F1,
                  M=(mask, "RGB"), F=(of["Rough"], ""), Has=(has, ""), Rough=(rough, ""), H=(hand, "RGB"), Metal=(metal_now, ""), Wear=(much, "")), P.MP_ROUGHNESS)
    g.give(g.code("return lerp(1, dot(M, F.rgb), Has * saturate(F.r + F.g + F.b));", F1, M=(mask, "RGB"), F=(of["Shade"], ""), Has=(has, "")), P.MP_AMBIENT_OCCLUSION)
    g.give(normal, P.MP_NORMAL)
    g.give(g.colour("Glow", 0, 0, 0, 1), P.MP_EMISSIVE_COLOR)
    return g.done(unreal.MaterialUsage.MATUSAGE_NANITE)


def glass_master():
    """A sight's lens, a syringe's window: thin, clear, bright where the sky is in it."""
    g = Graph("M_WeaponGlass")
    g.m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    g.m.set_editor_property("translucency_lighting_mode", unreal.TranslucencyLightingMode.TLM_SURFACE_PER_PIXEL_LIGHTING)
    g.give(g.colour("Tint", 1, 1, 1, 1), P.MP_BASE_COLOR)
    g.give(g.number("Rough", 0.05), P.MP_ROUGHNESS)
    g.give(g.number("Clear", 0.1), P.MP_OPACITY)
    return g.done()


def arms_master(weave, leather, white_mask):
    """The gloves and the sleeves of one picture: leather's grain on the one, a ripstop's weave on the other
    (the mesh's own colours tell them apart: green the sleeve, red the finger ends, where the picture has bare
    nails that a gloved hand does not)."""
    g = Graph("M_ViewArms")
    where = g.node(unreal.MaterialExpressionVertexColor)
    colour = g.picture("ColourMap", unreal.load_asset(WHITE), KIND.SAMPLERTYPE_COLOR)
    normal = g.picture("NormalMap", unreal.load_asset(FLAT), KIND.SAMPLERTYPE_NORMAL)
    mask = g.picture("MaskMap", white_mask, KIND.SAMPLERTYPE_MASKS)
    cloth = g.picture("WeaveMap", weave, KIND.SAMPLERTYPE_NORMAL, g.tiled(g.number("WeaveTile", 26.0)))
    grain = g.picture("LeatherMap", leather, KIND.SAMPLERTYPE_NORMAL, g.tiled(g.number("LeatherTile", 15.0)))
    glove, sleeve = g.colour("GloveTint", 0.52, 0.50, 0.45, 1), g.colour("SleeveTint", 0.62, 0.60, 0.55, 1)
    # A sleeve of one colour (another team's, a civilian's shirt) keeps the picture's folds.
    plain, by = g.colour("SleeveColour", 0.2, 0.2, 0.2, 1), g.number("SleeveBy", 0.0)
    g.give(g.code("float3 c = C * lerp(G.rgb, S.rgb, W.g); float l = dot(C, float3(0.3, 0.59, 0.11)); c = lerp(c, Own.rgb * (0.55 + 1.6 * l), By * W.g); return c;", F3,
                  C=(colour, "RGB"), G=(glove, ""), S=(sleeve, ""), W=(where, ""), Own=(plain, ""), By=(by, "")), P.MP_BASE_COLOR)
    g.give(g.code("float2 n = N.xy * lerp(1, 0.15, saturate(W.r * 1.6)) + lerp(L.xy * 0.55, V.xy * 0.5, W.g); return normalize(float3(n, max(N.z, 0.2)));", F3,
                  N=(normal, "RGB"), L=(grain, "RGB"), V=(cloth, "RGB"), W=(where, "")), P.MP_NORMAL)
    g.give(g.code("float r = lerp(0.62, 0.92, W.g) + (M.g - 0.6) * 0.35; return clamp(r + (1 - L.z) * 0.5 * (1 - W.g), 0.35, 1);", F1,
                  M=(mask, "RGB"), L=(grain, "RGB"), W=(where, "")), P.MP_ROUGHNESS)
    g.give(g.node(unreal.MaterialExpressionConstant, r=0.35), P.MP_SPECULAR)
    return g.done(unreal.MaterialUsage.MATUSAGE_SKELETAL_MESH)


def linear(html):
    c = [int(html[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return unreal.LinearColor(*([x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]))


def instance(name, parent, numbers=None, colours=None, pictures=None):
    m = fresh("MI_" + name, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(m, parent)
    for k, v in (numbers or {}).items():
        MEL.set_material_instance_scalar_parameter_value(m, k, v)
    for k, v in (colours or {}).items():
        MEL.set_material_instance_vector_parameter_value(m, k, v)
    for k, v in (pictures or {}).items():
        if v:
            MEL.set_material_instance_texture_parameter_value(m, k, v)
    MEL.update_material_instance(m)
    EAL.save_loaded_asset(m)
    return m


def source_of(path):
    return os.path.join(EXPORT, path[7:]) if path.startswith("import:") else os.path.join(REPO, path[6:])


def material(name, spec, solid, glass):
    albedo = spec.get("albedo") or "ffffffff"
    rough, metal = min(1.0, float(spec["roughness"])), float(spec["metallic"])
    if spec.get("alpha") == 1:
        return instance(name, glass, {"Rough": max(0.03, rough), "Clear": max(0.06, int(albedo[6:8], 16) / 255.0 * 0.8)}, {"Tint": linear(albedo)})
    numbers = {"Rough": rough, "Metal": metal, "HasMask": 0.0, "GreyIsMetal": 0.0, "Wear": 1.0}
    colours, pictures = {"Tint": linear(albedo)}, {}
    maps = spec["maps"]
    if spec.get("emission") and not maps and not name.startswith("prop_"):
        colours["Glow"] = linear(spec["emission"])

    def taken(slot, kind):
        path = maps.get(slot)
        if not path:
            return None
        folder = os.path.basename(os.path.dirname(source_of(path)))
        folder = os.path.basename(os.path.dirname(os.path.dirname(source_of(path)))) if folder == "textures" else folder
        stem = os.path.splitext(os.path.basename(path.replace("import:", "")))[0]
        return texture(source_of(path), ("T_%s_%s" % (folder, stem)).replace("T_Weapons_", "T_"), kind)

    pictures["ColourMap"] = taken("albedo_texture", "colour")
    pictures["NormalMap"] = taken("normal_texture", "normal")
    pictures["MaskMap"] = taken("roughness_texture", "mask")
    if pictures["MaskMap"]:
        numbers["HasMask"] = 1.0
        axis = [unreal.LinearColor(1, 0, 0, 0), unreal.LinearColor(0, 1, 0, 0), unreal.LinearColor(0, 0, 1, 0)]
        r, m, a = spec["channels"]
        colours.update({"RoughFrom": axis[r], "MetalFrom": axis[m], "ShadeFrom": axis[a] if maps.get("ao_texture") else unreal.LinearColor(0, 0, 0, 0)})
    elif "shotgun" in name:
        # (The pack gives this one a colour alone: steel and dark wood.)
        numbers.update({"GreyIsMetal": 1.0, "Rough": 0.42})
    if name.startswith("prop_gauze"):
        numbers["Wear"] = 0.0
    return instance(name, solid, numbers, colours, pictures)


def found(folder, cls):
    out = []
    for a in EAL.list_assets(folder, True):
        o = unreal.load_asset(a)
        if isinstance(o, cls):
            out.append(o)
    return out


def move(o, path):
    if EAL.does_asset_exist(path):
        EAL.delete_asset(path)
    EAL.rename_loaded_asset(o, path)
    return unreal.load_asset(path)


def slots(mesh, looks, prop):
    all_ = mesh.get_editor_property(prop)
    see_through = False
    for i, s in enumerate(all_):
        name = str(s.get_editor_property("material_slot_name"))
        look = looks.get(name)
        if not look:
            unreal.log_error("[weapons] %s: no material %s" % (mesh.get_name(), name))
            continue
        see_through = see_through or name.startswith("glass_") or name == "prop_window"
        s.set_editor_property("material_interface", look)
        all_[i] = s
    mesh.set_editor_property(prop, all_)
    return see_through


def model(stem, name, looks, near):
    """`near`: seen only at arm's length (no Nanite, one level of detail)."""
    raw = "%s/%s" % (RAW, stem)
    bring(os.path.join(EXPORT, stem + ".glb"), raw)
    all_ = found(raw, unreal.StaticMesh)
    if len(all_) != 1:
        unreal.log_error("[weapons] %s: %d meshes" % (stem, len(all_)))
        return None
    mesh = move(all_[0], "%s/Meshes/%s" % (HOME, name))
    clear = slots(mesh, looks, "static_materials")
    nanite = mesh.get_editor_property("nanite_settings")
    # (Nanite draws no glass: a sight would lose its lens.)
    nanite.set_editor_property("enabled", not near and not clear)
    mesh.set_editor_property("nanite_settings", nanite)
    if clear and not near:
        mesh.set_editor_property("lod_group", "HighDetail")
    return mesh


def sockets(mesh, spots):
    for s in mesh.get_editor_property("sockets") if hasattr(mesh, "sockets") else []:
        mesh.remove_socket(s)
    for name, (at, turn) in spots.items():
        s = unreal.new_object(unreal.StaticMeshSocket, mesh)
        s.set_editor_property("socket_name", name)
        s.set_editor_property("relative_location", at)
        s.set_editor_property("relative_rotation", turn)
        mesh.add_socket(s)


def spots_of(key, facts):
    """The hands' and the weapon's own places, in the mesh's axes: glTF (x, y, z) m = Unreal (x, z, y) x 100 cm.
    A hand's turn is its bone's in that space; the muzzle's X looks along the barrel, the port's to the right."""
    def at(v):
        return unreal.Vector(v[0] * 100, v[2] * 100, v[1] * 100)

    gun, grips, out = facts["guns"][key], facts["grips"], {}
    for socket, grip in (("grip_r", key + ".grip"), ("grip_l", key + ".fore")):
        if grip in grips:
            q = grips[grip]["turn"]
            out[socket] = (at(grips[grip]["at"]), unreal.Quat(-q[0], -q[2], -q[1], q[3]).rotator())
    ahead, right = unreal.Rotator(roll=0, pitch=0, yaw=-90), unreal.Rotator(roll=0, pitch=0, yaw=0)
    for socket, turn in (("muzzle", ahead), ("eject", right), ("sight", ahead)):
        spot = gun.get(socket) or (gun.get("mag") if socket == "eject" else None)
        if spot:
            out[socket] = (at(spot), turn)
    return out


def main():
    with open(os.path.join(EXPORT, "weapons.json"), encoding="utf-8") as f:
        said = json.load(f)
    with open(os.path.join(HERE, "weapon_facts.json"), encoding="utf-8") as f:
        told = f.read()
    facts = json.loads(told)
    if ONLY == "facts":
        the_set = unreal.load_asset(HOME + "/WowGunSet")
        the_set.set_editor_property("facts", told)
        for key, gun in facts["guns"].items():
            whole = unreal.load_asset(HOME + "/Meshes/SM_Gun_" + key)
            if whole and gun["kind"] != "prop":
                sockets(whole, spots_of(key, facts))
                EAL.save_loaded_asset(whole, False)
        EAL.save_loaded_asset(the_set, False)
        say("the facts of %d models" % len(facts["guns"]))
        return
    drawn = os.path.join(EXPORT, "surfaces")
    weapon_surfaces.draw(drawn)
    wear = texture(os.path.join(drawn, "wear.png"), "T_wear", "mask")
    weave = texture(os.path.join(drawn, "weave_normal.png"), "T_weave_normal", "normal")
    leather = texture(os.path.join(drawn, "leather_normal.png"), "T_leather_normal", "normal")
    solid, glass = weapon_master(wear, wear), glass_master()
    looks = {name: material(name, spec, solid, glass) for name, spec in said["materials"].items()}
    skin = "assets/weapons/fp_arms/textures/material_"
    pics = {k: texture(os.path.join(REPO, skin + stem + ".png"), "T_fp_arms_" + stem, kind) for k, stem, kind in
            (("ColourMap", "baseColor", "colour"), ("NormalMap", "normal", "normal"), ("MaskMap", "metallicRoughness", "mask"))}
    looks["arms"] = instance("arms", arms_master(weave, leather, wear), pictures=pics)
    if ONLY == "looks":
        say("%d materials" % len(looks))
        return

    out = HOME + "/WowGunSet"
    if EAL.does_asset_exist(out):
        the_set = unreal.load_asset(out)
    else:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.WowGunSet)
        the_set = TOOLS.create_asset("WowGunSet", HOME, unreal.WowGunSet, factory)
    keep, guns = [], dict(the_set.get_editor_property("guns"))
    for key, gun in facts["guns"].items():
        if ONLY and not key.startswith(ONLY):
            continue
        look = unreal.WowGunLook()
        whole = model("gun_" + key, "SM_Gun_" + key, looks, False)
        if gun["kind"] != "prop":
            sockets(whole, spots_of(key, facts))
        look.set_editor_property("whole", whole)
        parts = {}
        if "mag" in gun["parts"]:
            parts["mag"] = model("mag_" + key, "SM_Mag_" + key, looks, True)
            look.set_editor_property("mag", parts["mag"])
        for part in gun["parts"]:
            if part != "mag":
                parts[part] = model("part_%s_%s" % (key, part), "SM_View_%s_%s" % (key, part), looks, True)
        look.set_editor_property("parts", {k: v for k, v in parts.items() if v})
        look.set_editor_property("ring", any(str(m.get_editor_property("material_slot_name")).startswith("glass_") for m in whole.get_editor_property("static_materials")))
        guns[key] = look
        keep += [whole] + [v for v in parts.values() if v]
    the_set.set_editor_property("guns", guns)
    the_set.set_editor_property("facts", told)
    the_set.set_editor_property("ring_mesh", unreal.load_asset("/Engine/BasicShapes/Plane"))
    the_set.set_editor_property("ring_material", unreal.load_asset("/Game/Soldier/Materials/M_SightRing"))

    if not ONLY or ONLY == "arms":
        bring(os.path.join(EXPORT, "arms.glb"), RAW + "/arms")
        mesh = found(RAW + "/arms", unreal.SkeletalMesh)[0]
        bones = mesh.get_editor_property("skeleton")
        shape = mesh.get_editor_property("physics_asset")
        if shape:
            mesh.set_editor_property("physics_asset", None)
            EAL.delete_loaded_asset(shape)
        keep.append(move(bones, HOME + "/Meshes/SK_ViewArms_Skeleton"))
        mesh = move(mesh, HOME + "/Meshes/SK_ViewArms")
        slots(mesh, looks, "materials")
        the_set.set_editor_property("arms", mesh)
        keep.append(mesh)
    for o in keep + [the_set]:
        EAL.save_loaded_asset(o, False)
    if EAL.does_directory_exist(RAW):
        EAL.delete_directory(RAW)

    # The weapons' numbers, from the table make_data.py writes.
    table = unreal.load_asset("/Game/Data/DT_Weapons")
    if table and unreal.DataTableFunctionLibrary.fill_data_table_from_csv_file(table, os.path.join(UNREAL, "Content", "Data", "Weapons.csv")):
        EAL.save_loaded_asset(table)
        say("%d weapons in the table" % len(unreal.DataTableFunctionLibrary.get_data_table_row_names(table)))
    say("%d models, %d materials" % (len(guns), len(looks)))


main()

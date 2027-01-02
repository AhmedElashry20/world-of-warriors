"""Brings in the soldier, the player's arms, the weapons and every clip, and fills the look set the
game draws with (/Game/Soldier/WowLookSet; Player/WowLookComponent.h). After `sh unreal/Tools/export_soldier.sh`:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_soldier.py" -AllowCommandletRendering
Where each model came from and its licence: docs/ASSETS.md and CREDITS.md."""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dyed  # noqa: E402
import scorched  # noqa: E402
import weathered  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
EXPORT = os.path.join(REPO, "unreal", "Import", "Soldier")
HOME = "/Game/Soldier"
RAW = HOME + "/Raw"
HOLDS = ("rifle", "marksman", "shotgun", "pistol")
MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
P = unreal.MaterialProperty
KIND = unreal.MaterialSamplerType


def say(text):
    unreal.log_warning("[soldier] " + text)


def bring(source, folder, name=None):
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=folder, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    if name:
        task.set_editor_property("destination_name", name)
    TOOLS.import_asset_tasks([task])


def texture(path, name, kind):
    """`kind`: colour, normal (green up, as Godot's), mask (several greys in one picture, or one)."""
    asset = "%s/Textures/%s" % (HOME, name)
    if not EAL.does_asset_exist(asset):
        bring(os.path.join(REPO, path[6:]), HOME + "/Textures", name)
    t = unreal.load_asset(asset)
    if t and kind != "colour":
        t.set_editor_property("srgb", False)
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP if kind == "normal" else unreal.TextureCompressionSettings.TC_MASKS)
        if kind == "normal":
            t.set_editor_property("flip_green_channel", True)
    if t:
        EAL.save_loaded_asset(t)
    return t


def fresh(name, cls, factory):
    path = "%s/Materials/%s" % (HOME, name)
    return unreal.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, HOME + "/Materials", cls, factory)


def master(name, clear=False):
    """Cloth, leather, metal: colour x tint, a normal, and roughness (green), metal (blue), shade (red)."""
    m = fresh(name, unreal.Material, unreal.MaterialFactoryNew())
    MEL.delete_all_material_expressions(m)
    y = [0]

    def node(cls, **props):
        y[0] += 160
        n = MEL.create_material_expression(m, cls, -900, y[0])
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def times(a, pin, b, bpin=""):
        n = node(unreal.MaterialExpressionMultiply)
        MEL.connect_material_expressions(a, pin, n, "A")
        MEL.connect_material_expressions(b, bpin, n, "B")
        return n

    tint = node(unreal.MaterialExpressionVectorParameter, parameter_name="Tint", default_value=unreal.LinearColor(1, 1, 1, 1))
    rough = node(unreal.MaterialExpressionScalarParameter, parameter_name="Rough", default_value=1.0)
    metal = node(unreal.MaterialExpressionScalarParameter, parameter_name="Metal", default_value=0.0)
    if clear:
        m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
        see = node(unreal.MaterialExpressionScalarParameter, parameter_name="Clear", default_value=0.1)
        for n, prop in ((tint, P.MP_BASE_COLOR), (rough, P.MP_ROUGHNESS), (metal, P.MP_METALLIC), (see, P.MP_OPACITY)):
            MEL.connect_material_property(n, "", prop)
    else:
        white = unreal.load_asset("/Engine/EngineResources/WhiteSquareTexture")
        flat = unreal.load_asset("/Engine/EngineMaterials/DefaultNormal")
        mask = STAND_IN
        colour = node(unreal.MaterialExpressionTextureSampleParameter2D, parameter_name="ColourMap", texture=white, sampler_type=KIND.SAMPLERTYPE_COLOR)
        normal = node(unreal.MaterialExpressionTextureSampleParameter2D, parameter_name="NormalMap", texture=flat, sampler_type=KIND.SAMPLERTYPE_NORMAL)
        MEL.connect_material_property(times(colour, "RGB", tint), "", P.MP_BASE_COLOR)
        MEL.connect_material_property(normal, "", P.MP_NORMAL)
        for param, pin, by, prop in (("RoughMap", "G", rough, P.MP_ROUGHNESS), ("MetalMap", "B", metal, P.MP_METALLIC), ("ShadeMap", "R", None, P.MP_AMBIENT_OCCLUSION)):
            # (With no map its number alone: the lerp's switch.)
            pic = node(unreal.MaterialExpressionTextureSampleParameter2D, parameter_name=param, texture=mask, sampler_type=KIND.SAMPLERTYPE_MASKS)
            has = node(unreal.MaterialExpressionScalarParameter, parameter_name="Has" + param, default_value=0.0)
            mix = node(unreal.MaterialExpressionLinearInterpolate, const_a=1.0)
            MEL.connect_material_expressions(pic, pin, mix, "B")
            MEL.connect_material_expressions(has, "", mix, "Alpha")
            MEL.connect_material_property(times(mix, "", by) if by else mix, "", prop)
        glow = node(unreal.MaterialExpressionVectorParameter, parameter_name="Glow", default_value=unreal.LinearColor(0, 0, 0, 1))
        MEL.connect_material_property(glow, "", P.MP_EMISSIVE_COLOR)
    if not clear:
        dyed.given(m)
        weathered.given(m)
        scorched.given(m)
    MEL.set_base_material_usage(m, unreal.MaterialUsage.MATUSAGE_SKELETAL_MESH, True)
    MEL.set_base_material_usage(m, unreal.MaterialUsage.MATUSAGE_NANITE, True)     # (the weapons)
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[soldier] %s: %s" % (name, e))
    EAL.save_loaded_asset(m)
    return m


RING = """float2 q = (UV - 0.5) * 2; float d = length(q); float soft = fwidth(d);
float dot_ = 1 - smoothstep(0.07 - soft, 0.07 + soft, d);
float ring = 1 - smoothstep(0.035 - soft, 0.035 + soft, abs(d - 0.72));
float tick = (d > 0.72 && d < 0.97) ? 1 - smoothstep(0.035 - soft, 0.035 + soft, min(abs(q.x), abs(q.y))) : 0;
return max(dot_, 0.9 * max(ring, tick)) * Seen;"""


def ring():
    """The sight's thin ring, four ticks and dot, red, as bright on the screen by day as by night."""
    m = fresh("M_SightRing", unreal.Material, unreal.MaterialFactoryNew())
    MEL.delete_all_material_expressions(m)
    m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    m.set_editor_property("two_sided", True)

    def node(cls, x, y, **props):
        n = MEL.create_material_expression(m, cls, x, y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def pin(name):
        i = unreal.CustomInput()
        i.set_editor_property("input_name", name)
        return i

    draw = node(unreal.MaterialExpressionCustom, -400, 200, code=RING, output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT1, inputs=[pin("UV"), pin("Seen")])
    MEL.connect_material_expressions(node(unreal.MaterialExpressionTextureCoordinate, -700, 200), "", draw, "UV")
    MEL.connect_material_expressions(node(unreal.MaterialExpressionScalarParameter, -700, 320, parameter_name="Seen", default_value=1.0), "", draw, "Seen")
    MEL.connect_material_property(draw, "", P.MP_OPACITY)
    red = node(unreal.MaterialExpressionConstant3Vector, -700, 0, constant=unreal.LinearColor(0.9, 0.02, 0.01, 1))
    bright = node(unreal.MaterialExpressionEyeAdaptationInverse, -400, 0)
    if not MEL.connect_material_expressions(red, "", bright, "LightValueInput"):
        unreal.log_error("[soldier] M_SightRing: not joined")
    MEL.connect_material_property(bright, "", P.MP_EMISSIVE_COLOR)
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[soldier] M_SightRing: %s" % e)
    EAL.save_loaded_asset(m)
    return m


SCOPE = """float2 size = 1 / float2(max(abs(ddx(UV.x)), 1e-6), max(abs(ddy(UV.y)), 1e-6));
float2 p = (UV - 0.5) * size; float px = size.y / 720; float r = size.y * 0.46; float d = length(p); float up = -p.y / max(d, 1);
float4 o = 0;
#define LAY(colour_, much_) { float k = saturate(much_); o = float4(lerp(o.rgb, colour_, k / max(k + o.a * (1 - k), 1e-5)), k + o.a * (1 - k)); }
#define BAND(at, half_) (1 - smoothstep((half_) - 0.5, (half_) + 0.5, abs(d - (at))))
LAY(float3(0.02, 0.07, 0.1), 0.06)
LAY(float3(0, 0, 0), 0.6 * pow(saturate((d - (r - 34 * px)) / (34 * px)), 1.6))
LAY(float3(1, 1, 1), 0.07 * BAND(r * 0.82, r * 0.03) * smoothstep(0.35, 0.6, up) * step(p.x, 0) * smoothstep(0.98, 0.9, up))
float2 q = abs(p); float along = max(q.x, q.y); float across = min(q.x, q.y); bool above = p.y < 0 && q.y > q.x;
float ink = (1 - smoothstep(0.1 * px, 1.1 * px, across)) * step(3 * px, along);
if (!above && along > r * 0.5) ink = max(ink, 1 - smoothstep(2 * px, 3 * px, across));
float gap = r * 0.08; float n = clamp(round(along / gap), 1, 5);
ink = max(ink, 1 - smoothstep(1.5 * px, 2.5 * px, length(float2(along - n * gap, across))));
LAY(float3(0.002, 0.002, 0.002), 0.95 * ink)
LAY(float3(0, 0, 0), 0.6 * (1 - smoothstep(2.1 * px, 3.1 * px, d)))
LAY(float3(1, 0.022, 0.01), 1 - smoothstep(1.4 * px, 2.4 * px, d))
LAY(float3(0, 0, 0), smoothstep(r - 0.7, r + 0.7, d))
LAY(float3(0.015, 0.015, 0.017) * saturate(1 - (d - r) / (13 * px)), smoothstep(r - 0.7, r + 0.7, d) * step(d, r + 13 * px))
LAY(float3(0.15, 0.155, 0.17), 0.55 * BAND(r + 1.5 * px, 1.0 * px) * smoothstep(0.2, 0.6, up))
return o;"""


def scope():
    """What the eye sees through a scope: the lens, its marks and lit dot, black all round (drawn over the whole screen)."""
    m = fresh("M_Scope", unreal.Material, unreal.MaterialFactoryNew())
    MEL.delete_all_material_expressions(m)
    m.set_editor_property("material_domain", unreal.MaterialDomain.MD_UI)
    m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    pin = unreal.CustomInput()
    pin.set_editor_property("input_name", "UV")
    draw = MEL.create_material_expression(m, unreal.MaterialExpressionCustom, -500, 0)
    for k, v in dict(code=SCOPE, output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT4, inputs=[pin]).items():
        draw.set_editor_property(k, v)
    MEL.connect_material_expressions(MEL.create_material_expression(m, unreal.MaterialExpressionTextureCoordinate, -800, 0), "", draw, "UV")
    for y, (channels, prop) in enumerate((("rgb", P.MP_EMISSIVE_COLOR), ("a", P.MP_OPACITY))):
        part = MEL.create_material_expression(m, unreal.MaterialExpressionComponentMask, -200, y * 160)
        for c in "rgba":
            part.set_editor_property(c, c in channels)
        MEL.connect_material_expressions(draw, "", part, "")
        if not MEL.connect_material_property(part, "", prop):
            unreal.log_error("[soldier] M_Scope: not joined")
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[soldier] M_Scope: %s" % e)
    EAL.save_loaded_asset(m)
    return m


def linear(html):
    c = [int(html[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return unreal.LinearColor(*([x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]))


SLOTS = (("albedo_texture", "ColourMap", "colour"), ("normal_texture", "NormalMap", "normal"), ("roughness_texture", "RoughMap", "mask"),
         ("metallic_texture", "MetalMap", "mask"), ("ao_texture", "ShadeMap", "mask"))


def material(name, spec, made, swap=None):
    """`swap`: another word in the colour map's name (the second team's cloth)."""
    v = spec["values"]
    maps = {k: p for k, p in spec["maps"].items() if p.startswith(("res://assets/", "res://unreal/Import/"))}
    clear = v.get("alpha", 0) == 1
    m = fresh("MI_" + name + ("_2" if swap else ""), unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(m, made["clear" if clear else "solid"])
    albedo = v.get("albedo", "ffffffff")
    put = MEL.set_material_instance_scalar_parameter_value
    MEL.set_material_instance_vector_parameter_value(m, "Tint", linear(albedo))
    put(m, "Rough", min(1.0, float(v.get("roughness", 1.0))))
    put(m, "Metal", float(v.get("metallic", 0.0)))
    if clear:
        put(m, "Clear", int(albedo[6:8], 16) / 255.0 if len(albedo) == 8 else 0.1)
    elif not maps and v.get("emission"):
        MEL.set_material_instance_vector_parameter_value(m, "Glow", linear(v["emission"]))
    for slot, param, kind in SLOTS:
        path = maps.get(slot)
        if not path or clear:
            continue
        if swap and slot == "albedo_texture":
            path = path.replace(*swap)
        # (Named for what they are on here, not by the file: two packs both have a "material_normal".)
        folder = os.path.basename(os.path.dirname(os.path.dirname(path)))
        stem = os.path.splitext(os.path.basename(path))[0]
        short = stem if "/Import/" in path else name.rsplit("_", 1)[0] + "_" + kind if "classic" in path else "%s_%s" % (folder, stem)
        t = texture(path, "T_" + short, kind)
        if t:
            MEL.set_material_instance_texture_parameter_value(m, param, t)
            if kind == "mask":
                put(m, "Has" + param, 1.0)
    MEL.update_material_instance(m)
    EAL.save_loaded_asset(m)
    return m


def found(folder, cls):
    out = []
    for a in EAL.list_assets(folder, True):
        o = unreal.load_asset(a)
        if isinstance(o, cls):
            out.append(o)
    return out


def move(o, path):
    """Under its own name, in place of an older one."""
    if EAL.does_asset_exist(path):
        EAL.delete_asset(path)
    EAL.rename_loaded_asset(o, path)
    return unreal.load_asset(path)


def slots(mesh, looks, static):
    """The mesh's materials by their slots' names (the importer's own copies are thrown away)."""
    prop = "static_materials" if static else "materials"
    all_ = mesh.get_editor_property(prop)
    for i, s in enumerate(all_):
        name = str(s.get_editor_property("material_slot_name"))
        if name not in looks:
            unreal.log_error("[soldier] %s: no material %s" % (mesh.get_name(), name))
            continue
        s.set_editor_property("material_interface", looks[name])
        all_[i] = s
    mesh.set_editor_property(prop, all_)


def main():
    global STAND_IN
    with open(os.path.join(EXPORT, "soldier.json"), encoding="utf-8") as f:
        said = json.load(f)
    # Afresh: the clips and meshes are only ever made here.
    if EAL.does_directory_exist(HOME):
        for part in ("Raw", "Clips", "Meshes"):
            if EAL.does_directory_exist("%s/%s" % (HOME, part)):
                EAL.delete_directory("%s/%s" % (HOME, part))
    mats = {k: v for k, v in said["materials"].items() if not k.startswith("tp_")}
    STAND_IN = texture(mats["rifle_0"]["maps"]["roughness_texture"] if "roughness_texture" in mats["rifle_0"]["maps"] else
                       next(m["maps"]["roughness_texture"] for m in mats.values() if "roughness_texture" in m["maps"]), "T_stand_in", "mask")
    made = {"solid": master("M_Soldier"), "clear": master("M_SoldierGlass", True)}
    looks = {name: material(name, spec, made) for name, spec in mats.items()}
    weathered.kit()
    second = {name: material(name, mats[name], made, ("_team0", "_team1")) for name in mats if "_team0" in mats[name]["maps"].get("albedo_texture", "")}

    out = "%s/WowLookSet" % HOME
    if EAL.does_asset_exist(out):
        the_set = unreal.load_asset(out)
    else:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.WowLookSet)
        the_set = TOOLS.create_asset("WowLookSet", HOME, unreal.WowLookSet, factory)
    keep = []
    for name, prop, clips in (("body", "body", "body_clips"), ("arms", "arms", "arms_clips")):
        raw = "%s/%s" % (RAW, name)
        bring(os.path.join(EXPORT, name + ".glb"), raw)
        moves = {}
        for a in found(raw, unreal.AnimSequence):
            full = a.get_name()
            clip = next((c.split("/")[1] for c in said["clips"] if c.startswith(name + "/") and full.endswith(c.split("/")[1])), None)
            if clip:
                a = move(a, "%s/Clips/%s_%s" % (HOME, name.capitalize(), clip))
                moves[clip] = a
                keep.append(a)
        mesh = found(raw, unreal.SkeletalMesh)[0]
        for extra in (mesh.get_editor_property("skeleton"), mesh.get_editor_property("physics_asset")):
            if extra:
                keep.append(move(extra, "%s/Meshes/%s_%s" % (HOME, name.capitalize(), type(extra).__name__)))
        mesh = move(mesh, "%s/Meshes/SK_%s" % (HOME, name.capitalize()))
        slots(mesh, looks, False)
        keep.append(mesh)
        the_set.set_editor_property(prop, mesh)
        the_set.set_editor_property(clips, moves)
        say("%s: %d clips, %s tall" % (name, len(moves), round(mesh.get_bounds().box_extent.z * 2)))
    guns, mags = {}, {}
    for hold in HOLDS:
        for part, into in (("gun", guns), ("mag", mags)):
            source = os.path.join(EXPORT, "%s_%s.glb" % (part, hold))
            if os.path.exists(source):
                raw = "%s/%s_%s" % (RAW, part, hold)
                bring(source, raw)
                mesh = move(found(raw, unreal.StaticMesh)[0], "%s/Meshes/SM_%s_%s" % (HOME, part.capitalize(), hold))
                slots(mesh, looks, True)
                # (Nanite draws no glass: the rifle's sight would lose its lens.)
                if any(m.material_interface and m.material_interface.get_base_material().get_editor_property("blend_mode") not in
                       (unreal.BlendMode.BLEND_OPAQUE, unreal.BlendMode.BLEND_MASKED) for m in mesh.static_materials):
                    nanite = mesh.get_editor_property("nanite_settings")
                    nanite.set_editor_property("enabled", False)
                    mesh.set_editor_property("nanite_settings", nanite)
                into[hold] = mesh
                keep.append(mesh)
    # From the frame a weapon has in the player's view to the one it has in the body's hands, in the
    # mesh's axes: glTF (x, y, z) m = Unreal (x, z, y) x 100 cm.
    shifts = {}
    for hold in HOLDS:
        a, b = said["corner_tp_" + hold], said["corner_" + hold]
        shifts[hold] = unreal.Vector((a[0] - b[0]) * 100, (a[2] - b[2]) * 100, (a[1] - b[1]) * 100)
    the_set.set_editor_property("guns", guns)
    the_set.set_editor_property("mags", mags)
    the_set.set_editor_property("body_shifts", shifts)
    the_set.set_editor_property("second_team", second)
    the_set.set_editor_property("ring_mesh", unreal.load_asset("/Engine/BasicShapes/Plane"))
    the_set.set_editor_property("ring_material", ring())
    the_set.set_editor_property("scope_material", scope())
    at = {hold: said["ring_" + hold] for hold in HOLDS if "ring_" + hold in said}
    the_set.set_editor_property("rings", {hold: unreal.Vector4(r[0] * 100, r[2] * 100, r[1] * 100, r[3] * 100) for hold, r in at.items()})
    the_set.set_editor_property("paces", {k.split("/")[1]: float(v["pace"]) for k, v in said["clips"].items() if k.startswith("body/") and v["pace"] > 0})
    for o in keep + [the_set]:
        EAL.save_loaded_asset(o, False)
    EAL.delete_directory(RAW)
    say("%d weapons, %d magazines, %d materials, %d of the second team's" % (len(guns), len(mags), len(looks), len(second)))


main()

"""The fronts of a district's houses in Unreal: the kit's pieces (Tools/kit) as Nanite meshes, set down as instances
where Tools/kit/build.py laid them out. import_city.py calls it: `prepare` before the walls are read (they are cut
by the same plan), `main` after. By itself, for a level already imported, it makes the pieces and their places
again (after a change to how a piece looks; when the layout itself has changed the walls must be cut anew too:
run import_city.py):
    UnrealEditor WorldOfWarriors.uproject -ExecutePythonScript="Tools/import_fronts.py cairo"
`materials` after the name: only the materials."""

import json
import os
import subprocess
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_materials  # noqa: E402
import make_front_textures  # noqa: E402

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
MASTERS = "/Game/Cities/Materials"
STACKS = "/Game/Cities/Textures"
PYTHON = "/usr/bin/python3"
# The mean colour of old Cairo's plaster, which each house's tint is laid on (a style's own: kit.wall).
WALL_COLOUR = (0.30, 0.216, 0.128, 1)
# The finishes in the order plan.json's `bands` names them (Tools/kit/place.py Layer.bases), as WowFronts.ush WowFinish
# draws them: brick or stone, a stone course's height, two-coloured or not, the colour, and what the second is of it.
FINISHES = {
    "ashlar": dict(numbers=dict(brick=0.0, course=0.34, striped=0.0), colours=dict(body=(0.345, 0.285, 0.198, 1), second=(1, 1, 1, 1))),
    "ablaq": dict(numbers=dict(brick=0.0, course=0.34, striped=1.0), colours=dict(body=(0.375, 0.315, 0.222, 1), second=(0.74, 0.50, 0.38, 1))),
    "brick": dict(numbers=dict(brick=1.0, course=0.34, striped=0.0), colours=dict(body=(0.80, 0.60, 0.62, 1), second=(1, 1, 1, 1))),
}


def say(text):
    unreal.log_warning("[fronts] " + text)


class Graph(city_materials.Graph):
    INCLUDE = "/Project/WowFronts.ush"

    def custom(self, name, index, size, value):
        """`size` numbers of an instance's own, from the `index`th on."""
        cls = unreal.MaterialExpressionPerInstanceCustomData3Vector if size == 3 else unreal.MaterialExpressionPerInstanceCustomData
        default = unreal.LinearColor(value, value, value, 1) if size == 3 else value
        return self.add(name, self.node(cls, data_index=index, const_default_value=default))

    def stack(self, name, asset, normal):
        kind = unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL if normal else unreal.MaterialSamplerType.SAMPLERTYPE_COLOR
        return self.add(name, self.node(unreal.MaterialExpressionTextureObjectParameter, parameter_name=name, texture=asset, sampler_type=kind))


def stacks():
    """The eight surfaces' pictures as two texture arrays (made once)."""
    out = []
    for what in ("colour", "normal"):
        name = "TA_front_" + what
        if EAL.does_asset_exist("%s/%s" % (STACKS, name)):
            out.append(EAL.load_asset("%s/%s" % (STACKS, name)))
            continue
        folder = os.path.join(REPO, "unreal", "Import", "Fronts")
        files = [os.path.join(folder, "%s_%d.tga" % (what, k)) for k in range(len(make_front_textures.LAYERS))]
        if not all(os.path.exists(f) for f in files):
            subprocess.check_call([PYTHON, os.path.join(HERE, "make_front_textures.py")])
        one = []
        for k, f in enumerate(files):
            task = unreal.AssetImportTask()
            for key, v in dict(filename=f, destination_path=STACKS + "/Fronts", destination_name="T_front_%s_%d" % (what, k), automated=True, replace_existing=True, save=False).items():
                task.set_editor_property(key, v)
            TOOLS.import_asset_tasks([task])
            t = EAL.load_asset("%s/Fronts/T_front_%s_%d" % (STACKS, what, k))
            normal = what == "normal"
            t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP if normal else unreal.TextureCompressionSettings.TC_BC7)
            t.set_editor_property("srgb", not normal)
            EAL.save_loaded_asset(t)
            one.append(t)
        out.append(unreal.WowFrontsLibrary.stack(one, STACKS, name))
    return out


def picture(looks, slot):
    """A picture of the city's own rooms and shops, to be seen behind the kit's glass."""
    for m in looks:
        if m["textures"].get(slot):
            return m["textures"][slot]
    return None


def wall_inputs(g):
    """What a wall is drawn from, as city_materials' own M_CityWall has it: the instances' numbers fit both."""
    for n, k in (("albedo_tex", "colour"), ("normal_tex", "normal"), ("rough_tex", "mask"), ("ao_tex", "mask"), ("sand_tex", "colour"), ("brick_tex", "colour"), ("brick_normal_tex", "normal"), ("wear_tex", "mask")):
        source = EAL.load_asset(MASTERS + "/M_CityWall")
        g.picture(n, MEL.get_material_default_texture_parameter_value(source, n), k)
    g.colour("tint")
    for n, v in (("metres", 2.2), ("worn", 0.0), ("whitewash", 0.0), ("streaks", 0.3), ("chroma_sun", 1.0), ("sand_settle", 1.0), ("relief", 1.4), ("ashlar", 0.0), ("patch_shift", 0.0), ("second_look", 0.8), ("wear_metres", 11.0)):
        g.scalar(n, v)
    g.colour("roof_tint")
    g.colour("brick_tint", (0.88, 0.88, 0.88, 1))


WALL = ("WowWall(Pw, Pdx, Pdy, Nw, %s, albedo_tex, normal_tex, rough_tex, ao_tex, sand_tex, brick_tex, brick_normal_tex, wear_tex, tint, metres, worn, whitewash, streaks, chroma_sun, "
        "sand_settle, relief, ashlar, roof_tint, brick_tint, patch_shift, second_look, wear_metres)")


def glass(looks=(), export=""):
    """A window's glass, and the room or the shop behind it."""
    g = Graph("M_FrontGlass")
    g.world(eye=True)
    g.vertex_colour()
    g.uv(slope=False)
    g.uv("Size", 1, slope=False)
    g.custom("Seed", 3, 1, 0.5)
    for n, k in (("shop_rooms", "colour"), ("shop_bare", "colour"), ("shop_depth", "plain")):
        g.picture(n, city_materials.shop_sheet(n) or city_materials.texture(picture(looks, n), REPO, export, n), k)
    g.night()
    g.weather()
    return g.finish("FWowSurface S = WowKitGlass(Pw, Pdx, Pdy, Nw, Eye, VA, Uv, Size, Seed, shop_rooms, shop_bare, shop_depth, Night);\n// (As the openings' shops: under a rain cloud the eye opens, and lamps left as by day would burn white.)\nS.Glow *= lerp(1.0, 0.3, saturate(Wet) * (1.0 - saturate(Night)));")


def masters(looks, export):
    """The kit's own materials, the same for every city: solid things, glass, a piece's share of the wall, the finishes."""
    colours, normals = stacks()
    out = {}
    g = Graph("M_FrontSolid")
    g.world()
    g.vertex_colour()
    g.uv()
    g.uv("Size", 1, slope=False)
    g.custom("Tint", 0, 3, -1.0)
    g.custom("Seed", 3, 1, 0.5)
    g.custom("Paint", 4, 3, 0.2)
    g.custom("Trim", 7, 3, 0.4)
    g.colour("plaster", WALL_COLOUR)
    g.stack("colours", colours, False)
    g.stack("normals", normals, True)
    g.night()
    out["solid"] = g.finish("FWowSurface S = WowKit(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), Uv, Uvx, Uvy, Size, Tint, Seed, Paint, Trim, plaster, colours, normals, Night);")

    out["glass"] = glass(looks, export)

    g = Graph("M_FrontWall")
    g.world()
    g.custom("House", 0, 3, 0.9)          # (not "Tint": the engine takes it for `tint`)
    if hasattr(city_materials, "Walls"):
        # (The walls' later shader, WowWalls.ush, asks each corner which house it is of: a piece has its own plaster.)
        g.stack("colours", colours, False)
        g.stack("normals", normals, True)
        g.colour("plaster", WALL_COLOUR)
        out["wall"] = g.finish("FWowSurface S = WowKitPlaster(Pw, Pdx, Pdy, Nw, House, plaster, colours, normals);")
    else:
        wall_inputs(g)
        out["wall"] = g.finish("FWowSurface S = %s;" % (WALL % "float4(House, 1.0)"))

    g = Graph("M_FrontFinish")
    g.world()
    g.stack("colours", colours, False)
    g.stack("normals", normals, True)
    for n, v in (("brick", 0.0), ("course", 0.34), ("striped", 0.0)):
        g.scalar(n, v)
    g.colour("body", (0.345, 0.285, 0.198, 1))
    g.colour("second", (0.74, 0.50, 0.38, 1))
    out["finish"] = g.finish("FWowSurface S = WowFinish(Pw, Pdx, Pdy, Nw, colours, normals, brick, course, striped, body, second);")
    return out


def dress(name, parent, folder, like, pictures=(), numbers=(), colours=()):
    """An instance of `parent` with the numbers and pictures of the city's own wall `like`, and then its own."""
    path = "%s/%s" % (folder, name)
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, folder, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.clear_all_material_instance_parameters(m)
    MEL.set_material_instance_parent(m, parent)
    if like:
        # (Only what the wall's own material knows too: asked for anything else, it answers nought.)
        its = like.get_base_material()
        both = lambda names: set(map(str, names(parent))) & set(map(str, names(its)))  # noqa: E731
        for n in both(MEL.get_scalar_parameter_names):
            MEL.set_material_instance_scalar_parameter_value(m, n, MEL.get_material_instance_scalar_parameter_value(like, n))
        for n in both(MEL.get_vector_parameter_names):
            MEL.set_material_instance_vector_parameter_value(m, n, MEL.get_material_instance_vector_parameter_value(like, n))
        for n in both(MEL.get_texture_parameter_names):
            t = MEL.get_material_instance_texture_parameter_value(like, n)
            if t:
                MEL.set_material_instance_texture_parameter_value(m, n, t)
    for n, v in dict(numbers).items():
        MEL.set_material_instance_scalar_parameter_value(m, n, v)
    for n, v in dict(colours).items():
        MEL.set_material_instance_vector_parameter_value(m, n, unreal.LinearColor(*v))
    for n, v in dict(pictures).items():
        if v:
            MEL.set_material_instance_texture_parameter_value(m, n, v)
    MEL.update_material_instance(m)
    EAL.save_loaded_asset(m)
    return m


def style_of(name):
    # (The streets' tools have a module of that name too, Tools/streets/kit.py: each to its own.)
    theirs = {k: sys.modules.pop(k) for k in list(sys.modules) if k.split(".")[0] == "kit"}
    sys.path.insert(0, HERE)
    try:
        import kit
        with open(os.path.join(folder_of(name), "city.json"), encoding="utf-8") as f:
            return kit.style_of(json.load(f))
    finally:
        sys.path.remove(HERE)
        for k in [k for k in sys.modules if k.split(".")[0] == "kit"]:
            del sys.modules[k]
        sys.modules.update(theirs)


def place_finishes(name):
    """The finishes as the city's own style wants them (`kit.finishes` in Tools/kit/<style>.py), over those above."""
    out = {}
    for b, v in style_of(name).finishes.items():
        f = FINISHES.get(b, FINISHES["ashlar"])
        out[b] = dict(numbers=dict(f["numbers"], **v.get("numbers", {})), colours=dict(f["colours"], **v.get("colours", {})))
    return out


def folder_of(name):
    return os.path.join(REPO, "unreal", "Import", "Cities", name)


def lay_out(name, near=None):
    """Tools/kit/build.py on this city, by the system's Python (it uses every core); whether it has a style of its own."""
    if not os.path.exists(os.path.join(folder_of(name), "fronts.json")):
        say("%s: no fronts.json (export the city again): its old fronts stay" % name)
        return False
    done = subprocess.run([PYTHON, os.path.join(HERE, "kit", "build.py"), name] + [str(k) for k in near or ()], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env={k: v for k, v in os.environ.items() if not k.startswith("PYTHON")})
    for line in done.stdout.decode("utf-8", "replace").strip().splitlines()[-12:]:
        say(line)
    return done.returncode == 0 and os.path.exists(os.path.join(folder_of(name), "kit", "plan.json"))


def prepare(name, city, looks, near=None):
    """Before import_city reads the walls: lays the fronts out and gives back `looks` with the finishes' materials after
    the city's own (the walls are cut and finished by WowFronts.cpp). `near`: (x, z, metres), only the houses there."""
    if not lay_out(name, near):
        return looks
    export, folder = folder_of(name), "/Game/Cities/%s/Materials" % name
    made = masters(city["materials"], export)
    out = list(looks)
    with open(os.path.join(export, "kit", "plan.json"), encoding="utf-8") as f:
        bands = json.load(f)["bands"]
    own = dict(FINISHES, **place_finishes(name))
    for b in bands:
        f = own[b]
        out.append(dress("MI_front_" + b, made["finish"], folder, None, (), f["numbers"], f["colours"]))
    return out


def take_down():
    """Godot's own air conditioners, hung by a hash at 2.3 m wherever that fell on a wall: across the kit's windows now,
    which has better ones and hangs them where there is room."""
    for a in unreal.get_editor_subsystem(unreal.EditorActorSubsystem).get_all_level_actors():
        if a.get_actor_label() != "CityProps":
            continue
        for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
            n = c.get_instance_count()
            if n and all(abs(c.get_instance_transform(k, True).translation.z - 230.0) < 0.5 for k in range(0, n, max(1, n // 20))):
                c.clear_instances()
                say("%d of Godot's air conditioners taken down" % n)


def main(name):
    """The pieces and their places, in the level now open."""
    export = folder_of(name)
    if not os.path.exists(os.path.join(export, "kit", "plan.json")):
        return ""
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        looks = json.load(f)["materials"]
    folder = "/Game/Cities/%s/Materials" % name
    solid, glass, wall = (EAL.load_asset("%s/%s" % (MASTERS, n)) for n in ("M_FrontSolid", "M_FrontGlass", "M_FrontWall"))
    plaster = dict(plaster=tuple(style_of(name).wall) + (1,))
    solid = dress("MI_front_solid", solid, folder, None, (), (), plaster)
    walls = []
    for i, m in enumerate(looks):
        own = "%s/MI_%02d_%s" % (folder, i, m["kind"])
        walls.append(dress("MI_front_wall_%02d" % i, wall, folder, EAL.load_asset(own), (), (), plaster if hasattr(city_materials, "Walls") else ()) if m["kind"] == "building" and EAL.does_asset_exist(own) else None)
    said = unreal.WowFrontsLibrary.build(export, "/Game/Cities/%s/Fronts" % name, walls, solid, glass)
    say(said or "%s: no fronts were made" % name)
    if said:
        take_down()
    return said


if __name__ == "__main__":
    town = sys.argv[1] if len(sys.argv) > 1 else "cairo"
    with open(os.path.join(folder_of(town), "city.json"), encoding="utf-8") as f:
        its = json.load(f)
    if "materials" in sys.argv:
        masters(its["materials"], folder_of(town))
    elif lay_out(town):
        masters(its["materials"], folder_of(town))
        levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
        levels.load_level("/Game/Maps/" + "".join(w.capitalize() for w in town.split("_")))
        main(town)
        levels.save_current_level()

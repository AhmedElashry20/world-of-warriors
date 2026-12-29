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
# The finishes' names in the order plan.json's `bands` has them (Tools/kit/place.py Layer.bases), and what each is
# laid of: its scan, how many metres the scan covers, its courses' height (0: as the scan has them), its colour.
FINISHES = {
    "ashlar": dict(scan="grey_plaster_03", metres=1.7, ashlar=0.34, tint=(1.10, 0.98, 0.80, 1)),
    "ablaq": dict(scan="grey_plaster_03", metres=1.7, ashlar=0.34, tint=(1.14, 1.02, 0.84, 1)),
    "brick": dict(scan="brick_wall_12", metres=1.55, ashlar=0.0, tint=(0.86, 0.62, 0.66, 1)),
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


def masters(looks, export):
    """The kit's own materials, the same for every city: solid things, glass, a piece's share of the wall, two-coloured stone."""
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
    g.stack("colours", colours, False)
    g.stack("normals", normals, True)
    g.night()
    out["solid"] = g.finish("FWowSurface S = WowKit(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), Uv, Uvx, Uvy, Size, Tint, Seed, Paint, Trim, colours, normals, Night);")

    g = Graph("M_FrontGlass")
    g.world(eye=True)
    g.vertex_colour()
    g.uv(slope=False)
    g.uv("Size", 1, slope=False)
    g.custom("Seed", 3, 1, 0.5)
    for n, k in (("shop_rooms", "colour"), ("shop_depth", "mask")):
        g.picture(n, city_materials.texture(picture(looks, n), REPO, export, n), k)
    g.night()
    out["glass"] = g.finish("FWowSurface S = WowKitGlass(Pw, Pdx, Pdy, Nw, Eye, VA, Uv, Size, Seed, shop_rooms, shop_depth, Night);")

    g = Graph("M_FrontWall")
    g.world()
    g.custom("House", 0, 3, 0.9)          # (not "Tint": the engine takes it for `tint`)
    wall_inputs(g)
    out["wall"] = g.finish("FWowSurface S = %s;" % (WALL % "float4(House, 1.0)"))

    g = Graph("M_FrontTwoStones")
    g.world()
    g.vertex_colour()
    wall_inputs(g)
    g.colour("second", (0.74, 0.50, 0.38, 1))
    out["ablaq"] = g.finish("FWowSurface S = %s; S = WowTwoStones(S, Pw, Nw, ashlar, second);" % (WALL % "float4(VRgb, VA)"))
    return out


def dress(name, parent, folder, like, pictures=(), numbers=(), colours=()):
    """An instance of `parent` with the numbers and pictures of the city's own wall `like`, and then its own."""
    path = "%s/%s" % (folder, name)
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, folder, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.clear_all_material_instance_parameters(m)
    MEL.set_material_instance_parent(m, parent)
    if like:
        for n in MEL.get_scalar_parameter_names(parent):
            MEL.set_material_instance_scalar_parameter_value(m, n, MEL.get_material_instance_scalar_parameter_value(like, n))
        for n in MEL.get_vector_parameter_names(parent):
            MEL.set_material_instance_vector_parameter_value(m, n, MEL.get_material_instance_vector_parameter_value(like, n))
        for n in MEL.get_texture_parameter_names(parent):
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


def scan(name, export):
    """A wall's four pictures of one of the repository's scans."""
    out = {}
    for slot, kind in (("albedo_tex", "diff"), ("normal_tex", "nor_gl"), ("rough_tex", "rough"), ("ao_tex", "ao")):
        path = "assets/textures/%s/%s_%s_1k.jpg" % (name, name, kind)
        if os.path.exists(os.path.join(REPO, path)):
            out[slot] = city_materials.texture("res://" + path, REPO, export)
    return out


def folder_of(name):
    return os.path.join(REPO, "unreal", "Import", "Cities", name)


def lay_out(name):
    """Tools/kit/build.py on this city, by the system's Python (it uses every core); whether it has a style of its own."""
    if not os.path.exists(os.path.join(folder_of(name), "fronts.json")):
        say("%s: no fronts.json (export the city again): its old fronts stay" % name)
        return False
    done = subprocess.run([PYTHON, os.path.join(HERE, "kit", "build.py"), name], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env={k: v for k, v in os.environ.items() if not k.startswith("PYTHON")})
    for line in done.stdout.decode("utf-8", "replace").strip().splitlines()[-12:]:
        say(line)
    return done.returncode == 0 and os.path.exists(os.path.join(folder_of(name), "kit", "plan.json"))


def prepare(name, city, looks):
    """Before import_city reads the walls: lays the fronts out and gives back `looks` with the finishes' materials after
    the city's own (the walls are cut and finished by WowFronts.cpp)."""
    if not lay_out(name):
        return looks
    export, folder = folder_of(name), "/Game/Cities/%s/Materials" % name
    made = masters(city["materials"], export)
    like = next((looks[i] for i, m in enumerate(city["materials"]) if m["kind"] == "building" and looks[i]), None)
    out = list(looks)
    with open(os.path.join(export, "kit", "plan.json"), encoding="utf-8") as f:
        bands = json.load(f)["bands"]
    for b in bands:
        f = FINISHES[b]
        out.append(dress("MI_front_" + b, made["ablaq"] if b == "ablaq" else EAL.load_asset(MASTERS + "/M_CityWall"), folder, like, scan(f["scan"], export),
                         dict(metres=f["metres"], ashlar=f["ashlar"], worn=0.0, whitewash=0.0, relief=1.6, second_look=0.0 if b == "brick" else 0.8), dict(tint=f["tint"])))
    return out


def main(name):
    """The pieces and their places, in the level now open."""
    export = folder_of(name)
    if not os.path.exists(os.path.join(export, "kit", "plan.json")):
        return ""
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        looks = json.load(f)["materials"]
    folder = "/Game/Cities/%s/Materials" % name
    solid, glass, wall = (EAL.load_asset("%s/%s" % (MASTERS, n)) for n in ("M_FrontSolid", "M_FrontGlass", "M_FrontWall"))
    walls = []
    for i, m in enumerate(looks):
        own = "%s/MI_%02d_%s" % (folder, i, m["kind"])
        walls.append(dress("MI_front_wall_%02d" % i, wall, folder, EAL.load_asset(own)) if m["kind"] == "building" and EAL.does_asset_exist(own) else None)
    said = unreal.WowFrontsLibrary.build(export, "/Game/Cities/%s/Fronts" % name, walls, solid, glass)
    say(said or "%s: no fronts were made" % name)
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

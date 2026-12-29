"""Makes the soldiers' faces: six men's heads for UWowFaceComponent, in /Game/MetaHumans (git-ignored).
The likeness and the skin are photographed men of the Microsoft Rocketbox library (MIT, assets/characters);
the face they are laid on, how it moves, its eyes, teeth and lashes are the engine's own MetaHuman content,
which may be used in an Unreal game but not put in a public repository: so this is run on each machine.
Build the editor target first, then:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_faces.py" -EnablePlugins=MetaHumanCharacter -AllowCommandletRendering
With words after the script's name only those steps are done: skins, looks, heads, or a man's name.
Without these assets the game draws the masked soldier as before."""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MEN = os.path.join(REPO, "assets", "characters")
WORK = os.path.join(REPO, "unreal", "Saved", "Faces")
HOME = "/Game/MetaHumans"
RAW = HOME + "/Raw"
EPIC = "/MetaHumanCharacter"
MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
FACE = unreal.WowFaceLibrary
P = unreal.MaterialProperty
KIND = unreal.MaterialSamplerType
SQUEEZE = unreal.TextureCompressionSettings
V2 = unreal.Vector2D
LC = unreal.LinearColor

# The engine's pictures and profiles that the materials use.
SHARED = {
    "T_SkinMicroNormal": "/Lookdev_UHM/Skin/Textures/T_SkinMicroNormal",
    "T_SkinMicroCavity": "/Lookdev_UHM/Skin/Textures/T_SkinMicroNormal_cavity",
    "T_FaceShade": "/Lookdev_UHM/Common/Textures/T_MH_BentNormal_AO",
    "T_Sclera": "/Lookdev_UHM/Eye/Textures/T_EyeSclera_D",
    "T_Iris": "/Lookdev_UHM/Eye/Textures/T_Iris001_01_D",
    "T_Teeth": "/Lookdev_UHM/Teeth/Textures/T_Teeth_BaseColor",
    "T_Lashes": "/Textures/Eyelashes/T_Eyelashes_L_SlightCurl_Coverage",
    "SSP_Skin": "/Lookdev_UHM/Skin/Materials/SSP_skin_unified",
}

# The men. `of`: his photographs. The skin's tone and how much hair is under it, then what grows on it as cards.
FACES = {
    "Salem": dict(of="male_adult_04", skin=dict(tone=(168, 118, 88), brows=0.35, beard=0.35, moustache=0.5, seed=4),
                  hair=dict(beard=1.0, beard_length=1.3, moustache=0.9, moustache_length=0.8), colour=(24, 19, 17), eyes=(0.055, 0.025, 0.012)),
    "Fahad": dict(of="male_adult_02", skin=dict(tone=(178, 128, 97), brows=0.45, beard=0.42, moustache=0.75, seed=2),
                  hair=dict(moustache=1.0, moustache_length=0.85), colour=(22, 18, 17), eyes=(0.05, 0.022, 0.01)),
    "Majed": dict(of="male_adult_08", skin=dict(tone=(172, 122, 92), brows=0.4, beard=0.6, moustache=0.7, seed=8),
                  hair=dict(beard=0.9, beard_length=0.7, moustache=0.9, moustache_length=0.6), colour=(27, 20, 16), eyes=(0.07, 0.033, 0.015)),
    "Bilal": dict(of="military_male_01", skin=dict(tone=(104, 68, 49), brows=0.35, beard=0.45, moustache=0.5, seed=5),
                  hair=dict(beard=0.7, beard_length=0.5, moustache=0.7, moustache_length=0.45), colour=(16, 13, 12), eyes=(0.03, 0.013, 0.007)),
    "Hamad": dict(of="male_adult_05", skin=dict(tone=(170, 119, 91), brows=0.3, beard=0.1, moustache=0.15, seed=6),
                  hair=dict(beard=1.0, beard_length=1.7, moustache=1.0, moustache_length=1.0), colour=(92, 86, 80), eyes=(0.06, 0.028, 0.014)),
    "Turki": dict(of="male_adult_01", skin=dict(tone=(184, 134, 103), brows=0.5, beard=0.5, moustache=0.6, seed=9),
                  hair=dict(beard=0.45, beard_length=0.45, moustache=0.8, moustache_length=0.55), colour=(25, 19, 17), eyes=(0.08, 0.04, 0.018)),
}

# The face's moves, each a pose of Epic's face rig.
BOTH = lambda **moves: " ".join("%sL=%s %sR=%s" % (n, v, n, v) for n, v in moves.items())
MOVES = {
    "BlinkL": "eyeBlinkL=1",
    "BlinkR": "eyeBlinkR=1",
    "Squint": BOTH(eyeSquintInner=0.9, eyeCheekRaise=0.5, eyeLowerLidUp=0.5),
    "Wide": BOTH(eyeWiden=0.8, browRaiseOuter=0.5, browRaiseIn=0.6),
    "BrowDown": BOTH(browDown=1.0, browLateral=0.7),
    "LookUp": BOTH(eyeLookUp=1.0),
    "LookDown": BOTH(eyeLookDown=1.0),
    "Jaw": "jawOpen=0.55",
    "Press": BOTH(mouthPressU=0.6, mouthPressD=0.6, mouthLipsPress=0.4, jawClench=0.6),
    "Pain": BOTH(browDown=0.9, browLateral=0.8, eyeSquintInner=1.0, eyeCheekRaise=0.9, noseWrinkle=0.8, noseWrinkleUpper=0.4, noseNasolabialDeepen=0.8,
                 mouthUpperLipRaise=0.45, mouthStretch=0.7, mouthLowerLipDepress=0.5, mouthCornerDepress=0.25, neckStretch=0.6) + " jawOpen=0.14",
}


def say(text):
    unreal.log_warning("[faces] " + str(text))


# What is where on the face: points of a Rocketbox head's photograph (they share one layout) and the same
# points on the archetype. (l, r: the pair's vertices; the photograph's right half is the man's left.)
def landmarks():
    with open(os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.engine_dir()),
                           "Plugins/MetaHuman/MetaHumanCharacter/Content/Face/IdentityTemplate/face_landmarks.json")) as f:
        epic = json.load(f)

    def curve(name):
        return [v if isinstance(v, int) else v.get("vID") for v in epic[name]["vIDs"]]

    def middle(ids, x=None):
        at = [p.x for p in FACE.where(ids)]
        x = (min(at) + max(at)) / 2 if x is None else x
        return min(zip(ids, at), key=lambda t: abs(t[1] - x))[0]

    lids = sum((curve("crv_eyelid_%s_%s" % (which, side)) for side in "lr" for which in ("upper", "lower")), [])
    upper, lower = epic["inner_lips"]["upperlip_zipper"], epic["inner_lips"]["lowerlip_zipper"]
    pairs = [((0.540, 0.286), 4009, 938), ((0.602, 0.284), 3896, 825), ((0.5495, 0.405), 6135, 12074), ((0.522, 0.250), 5117, 2046), ((0.605, 0.262), 5134, 2063)]
    pairs += [(at, middle(curve("crv_eyelid_%s_l" % which)), middle(curve("crv_eyelid_%s_r" % which))) for at, which in (((0.570, 0.2715), "upper"), ((0.570, 0.2985), "lower"))]
    single = [((0.5, 0.389), 12104), ((0.5, 0.424), 12071)]
    # (The nose's tip, its root and its foot, the chin, and the nostrils' wings.)
    found = FACE.vertices_at([V2(0.5, 0.468), V2(0.5, 0.355), V2(0.5, 0.517), V2(0.5, 0.69), V2(0.582, 0.475), V2(0.418, 0.475)])
    single += list(zip(((0.5, 0.335), (0.5, 0.275), (0.5, 0.363), (0.5, 0.485)), found[:4]))
    pairs.append(((0.535, 0.350), found[4], found[5]))
    for lip in (upper, lower):
        single.append(((0.5, 0.402), middle(lip, 0.0)))
        pairs.append(((0.524, 0.4025), middle(lip, 1.15), middle(lip, -1.15)))
    at, ids = [], []
    for (u, v), left, right in pairs:
        at += [V2(u, v), V2(1 - u, v)]
        ids += [left, right]
    for (u, v), vertex in single:
        at.append(V2(u, v))
        ids.append(vertex)
    return at, ids, lids, upper + lower


def bring(source, folder, name=None):
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=folder, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    if name:
        task.set_editor_property("destination_name", name)
    TOOLS.import_asset_tasks([task])


def man_of(name):
    folder = "%s/%s" % (RAW, name)
    if not EAL.does_directory_exist(folder):
        bring(os.path.join(MEN, name, name + ".fbx"), folder)
    for path in EAL.list_assets(folder, True):
        asset = unreal.load_asset(path)
        if isinstance(asset, unreal.SkeletalMesh):
            return asset
    raise RuntimeError("no head in " + name)


def picture(source, name, kind):
    """`kind`: colour, normal (green down, as Unreal's), mask (three greys), strands (a mask that keeps its cover when small)."""
    bring(source, HOME + "/Textures", name)
    t = unreal.load_asset("%s/Textures/%s" % (HOME, name))
    t.set_editor_property("srgb", kind == "colour")
    t.set_editor_property("compression_settings", {"colour": SQUEEZE.TC_BC7, "normal": SQUEEZE.TC_NORMALMAP}.get(kind, SQUEEZE.TC_MASKS))
    if kind == "strands":
        t.set_editor_property("do_scale_mips_for_alpha_coverage", True)
        t.set_editor_property("alpha_coverage_thresholds", unreal.Vector4(0.33, 0, 0, 0))
    t.set_editor_property("lod_group", unreal.TextureGroup.TEXTUREGROUP_CHARACTER_NORMAL_MAP if kind == "normal" else unreal.TextureGroup.TEXTUREGROUP_CHARACTER)
    EAL.save_loaded_asset(t)
    return t


def shared(name):
    path = "%s/Shared/%s" % (HOME, name)
    if not EAL.does_asset_exist(path):
        # (A commandlet does not know the plugin's content until it has looked.)
        unreal.AssetRegistryHelpers.get_asset_registry().scan_paths_synchronous([EPIC + SHARED[name].rsplit("/", 1)[0]], False)
        if not EAL.duplicate_asset(EPIC + SHARED[name], path):
            raise RuntimeError("%s is not there: run with -EnablePlugins=MetaHumanCharacter" % SHARED[name])
        EAL.save_asset(path, False)
    return unreal.load_asset(path)


def of_the_men(names):
    """The fitted faces and their skins, as files in Saved/Faces and pictures in the project."""
    at, ids, lids, lips = landmarks()
    os.makedirs(WORK, exist_ok=True)
    for name in names:
        f = FACES[name]
        man, out = man_of(f["of"]), os.path.join(WORK, name)
        said = FACE.fit(man, "_head", unreal.Vector4(0.2, 0.12, 0.8, 0.62), at, ids, lids, lips, out + ".face")
        if not said:
            raise RuntimeError("%s was not fitted" % name)
        say("%s: %s" % (name, said))
        wish = unreal.WowSkinWish()
        for k, v in f["skin"].items():
            wish.set_editor_property(k, unreal.Color(r=v[0], g=v[1], b=v[2], a=255) if k == "tone" else v)
        wish.set_editor_property("hair", unreal.Color(r=f["colour"][0], g=f["colour"][1], b=f["colour"][2], a=255))
        if not FACE.bake_skin(man, "_head", unreal.Vector4(0.1, 0.05, 0.9, 0.7), at, ids, out + ".face", os.path.join(MEN, f["of"]), wish, out):
            raise RuntimeError("%s's skin was not made" % name)
        for end, kind in (("D", "colour"), ("N", "normal"), ("M", "mask")):
            picture("%s_%s.png" % (out, end), "T_%s_%s" % (name, end), kind)


class Look:
    """A material written as a few lines of shader over its pictures."""

    def __init__(self, name, **props):
        path = "%s/Materials/%s" % (HOME, name)
        self.name = name
        self.m = unreal.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, HOME + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
        MEL.delete_all_material_expressions(self.m)
        for k, v in props.items():
            self.m.set_editor_property(k, v)
        self.y = 0

    def node(self, cls, **props):
        self.y += 170
        n = MEL.create_material_expression(self.m, cls, -900, self.y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def number(self, name, value):
        return self.node(unreal.MaterialExpressionScalarParameter, parameter_name=name, default_value=value)

    def colour(self, name, value):
        return self.node(unreal.MaterialExpressionVectorParameter, parameter_name=name, default_value=LC(*value, 1))

    def map(self, name, texture, at=None):
        kinds = {SQUEEZE.TC_NORMALMAP: KIND.SAMPLERTYPE_NORMAL, SQUEEZE.TC_MASKS: KIND.SAMPLERTYPE_MASKS}
        how = kinds.get(texture.get_editor_property("compression_settings"), KIND.SAMPLERTYPE_COLOR if texture.get_editor_property("srgb") else KIND.SAMPLERTYPE_LINEAR_COLOR)
        n = self.node(unreal.MaterialExpressionTextureSampleParameter2D, parameter_name=name, texture=texture, sampler_type=how)
        if at:
            self.join(at, n, "Coordinates")
        return n

    def join(self, a, b, pin):
        node, out = a if isinstance(a, tuple) else (a, "")
        if not MEL.connect_material_expressions(node, out, b, pin):
            unreal.log_error("[faces] %s: %s not joined" % (self.name, pin))

    def code(self, text, wide, **inputs):
        pins = []
        for name in inputs:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            pins.append(i)
        n = self.node(unreal.MaterialExpressionCustom, code=text, output_type=getattr(unreal.CustomMaterialOutputType, "CMOT_FLOAT%d" % wide), inputs=pins)
        for name, a in inputs.items():
            self.join(a, n, name)
        return n

    def put(self, a, prop):
        node, out = a if isinstance(a, tuple) else (a, "")
        if not MEL.connect_material_property(node, out, prop):
            unreal.log_error("[faces] %s: %s not joined" % (self.name, prop))

    def done(self):
        MEL.set_base_material_usage(self.m, unreal.MaterialUsage.MATUSAGE_SKELETAL_MESH, True)
        MEL.set_base_material_usage(self.m, unreal.MaterialUsage.MATUSAGE_MORPH_TARGETS, True)
        for e in MEL.recompile_material(self.m) or []:
            unreal.log_error("[faces] %s: %s" % (self.name, e))
        EAL.save_loaded_asset(self.m)
        return self.m


def skin():
    """Skin: his colour and relief, pores that fade with distance, light that goes in and comes out red."""
    white = unreal.load_asset("%s/Textures/T_%s_D" % (HOME, next(iter(FACES))))
    k = Look("M_FaceSkin", shading_model=unreal.MaterialShadingModel.MSM_SUBSURFACE_PROFILE, subsurface_profile=shared("SSP_Skin"))
    uv = k.node(unreal.MaterialExpressionTextureCoordinate)
    fine = k.node(unreal.MaterialExpressionTextureCoordinate, u_tiling=24.0, v_tiling=24.0)
    colour = k.map("Colour", white, uv)
    relief = k.map("Relief", unreal.load_asset("%s/Textures/T_%s_N" % (HOME, next(iter(FACES)))), uv)
    kinds = k.map("Kinds", unreal.load_asset("%s/Textures/T_%s_M" % (HOME, next(iter(FACES)))), uv)
    pores = k.map("Pores", shared("T_SkinMicroNormal"), fine)
    cavity = k.map("Cavity", shared("T_SkinMicroCavity"), fine)
    shade = k.map("Shade", shared("T_FaceShade"), uv)
    # (Pores are for a near look: gone by three metres, before they could shimmer.)
    near = k.code("return saturate(1.15 - D / 300);", 1, D=k.node(unreal.MaterialExpressionPixelDepth))
    wet = k.number("Sweat", 0.25)
    k.put(k.code("return C * lerp(1, saturate(0.35 + Cav), 0.35 * Near * (1 - K.g));", 3, C=(colour, "RGB"), Cav=(cavity, "R"), Near=near, K=(kinds, "RGB")), P.MP_BASE_COLOR)
    k.put(k.code("return normalize(float3(N.xy + M.xy * 0.55 * Near * (1 - 0.7 * K.g), N.z));", 3, N=(relief, "RGB"), M=(pores, "RGB"), Near=near, K=(kinds, "RGB")), P.MP_NORMAL)
    k.put(k.code("float r = lerp(0.40, 0.66, K.r) - 0.10 * Wet; r = lerp(r, 0.36, K.b * 0.8); r += (1 - Cav) * 0.12 * Near; return saturate(lerp(r, 0.72, K.g * 0.7));",
                 1, K=(kinds, "RGB"), Wet=wet, Cav=(cavity, "R"), Near=near), P.MP_ROUGHNESS)
    k.put(k.code("return 0.42 * lerp(1, saturate(0.2 + Cav), 0.7 * Near) * (0.4 + 0.6 * A) * (1 - 0.6 * K.g);", 1, K=(kinds, "RGB"), Cav=(cavity, "R"), Near=near, A=(shade, "A")), P.MP_SPECULAR)
    k.put((shade, "A"), P.MP_AMBIENT_OCCLUSION)
    k.put(k.code("return 1 - 0.8 * K.g;", 1, K=(kinds, "RGB")), P.MP_OPACITY)
    return k.done()


# The eye: the iris lies behind the cornea, so it shifts as one looks from the side; a dark rim where it
# meets the white, the pupil, and wet over all.
def eye():
    k = Look("M_FaceEye")
    uv = k.node(unreal.MaterialExpressionTextureCoordinate)
    size = k.number("IrisSize", 0.155)
    deep = k.number("Deep", 0.16)
    see = k.node(unreal.MaterialExpressionTransform, transform_source_type=unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_WORLD,
                 transform_type=unreal.MaterialVectorCoordTransform.TRANSFORM_TANGENT)
    k.join(k.node(unreal.MaterialExpressionCameraVectorWS), see, "")
    at = k.code("float2 q = UV - 0.5; float r = length(q) / Size; float2 s = q - View.xy / max(0.4, View.z) * Deep * Size * saturate(1 - r * r); return 0.5 + s / Size * 0.455;",
                2, UV=uv, Size=size, Deep=deep, View=see)
    iris = k.map("Iris", shared("T_Iris"), at)
    white = k.map("White", shared("T_Sclera"), k.code("return 0.5 + (UV - 0.5) * 0.92;", 2, UV=uv))
    tint = k.colour("IrisColour", (0.055, 0.025, 0.012))
    inside = k.code("return 1 - smoothstep(0.88, 1.06, length(UV - 0.5) / Size);", 1, UV=uv, Size=size)
    k.put(k.code("""float d = length(At - 0.5) / 0.455;
float3 i = Tint * (0.35 + dot(I, float3(0.4, 0.4, 0.2)) * 9) * lerp(1.25, 0.5, smoothstep(0.35, 0.95, d));
i *= smoothstep(0.24, 0.31, d);
float3 w = W * W * float3(0.80, 0.78, 0.74) * 0.9;
w *= lerp(1, 0.55, smoothstep(1.35, 1.0, length(UV - 0.5) / Size));
return lerp(w, i, In);""", 3, At=at, I=(iris, "RGB"), Tint=tint, W=(white, "RGB"), UV=uv, Size=size, In=inside), P.MP_BASE_COLOR)
    k.put(k.code("return lerp(0.16, 0.045, In);", 1, In=inside), P.MP_ROUGHNESS)
    k.put(k.code("return lerp(0.45, 0.6, In);", 1, In=inside), P.MP_SPECULAR)
    return k.done()


def under_lids():
    """The lids' and lashes' shadow on the eye (the vertices' red says how deep)."""
    k = Look("M_FaceShade", blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_UNLIT)
    k.put(k.node(unreal.MaterialExpressionConstant3Vector, constant=LC(0.012, 0.004, 0.003, 1)), P.MP_EMISSIVE_COLOR)
    k.put(k.code("return saturate(V.r) * 0.85;", 1, V=k.node(unreal.MaterialExpressionVertexColor)), P.MP_OPACITY)
    return k.done()


def teeth():
    k = Look("M_FaceTeeth")
    k.put(k.code("return T * T * float3(0.62, 0.55, 0.5);", 3, T=(k.map("Colour", shared("T_Teeth")), "RGB")), P.MP_BASE_COLOR)
    k.put(k.node(unreal.MaterialExpressionConstant, r=0.22), P.MP_ROUGHNESS)
    k.put(k.node(unreal.MaterialExpressionConstant, r=0.4), P.MP_SPECULAR)
    return k.done()


def lashes():
    k = Look("M_FaceLash", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.25)
    k.put(k.node(unreal.MaterialExpressionConstant3Vector, constant=LC(0.006, 0.005, 0.004, 1)), P.MP_BASE_COLOR)
    k.put(k.node(unreal.MaterialExpressionConstant, r=0.55), P.MP_ROUGHNESS)
    k.put((k.map("Strands", shared("T_Lashes")), "R"), P.MP_OPACITY_MASK)
    return k.done()


def hair():
    """Hair cards: each strand its own shade, darker at the root, shining along itself."""
    k = Look("M_FaceHair", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.33, shading_model=unreal.MaterialShadingModel.MSM_HAIR)
    strands = k.map("Strands", unreal.load_asset(HOME + "/Textures/T_FaceHair"))
    along = k.node(unreal.MaterialExpressionVertexColor)
    k.put(k.code("float s = lerp(0.55, 1.6, S.g) * lerp(0.45, 1.0, saturate(V.r * 1.6)) * lerp(0.7, 1.0, S.b); float3 c = C * s; return lerp(c, Old, step(V.g, Grey) * (0.4 + 0.6 * S.g));",
                 3, S=(strands, "RGB"), V=along, C=k.colour("HairColour", (0.012, 0.009, 0.007)), Old=k.colour("GreyColour", (0.42, 0.40, 0.38)), Grey=k.number("Grey", 0.0)), P.MP_BASE_COLOR)
    k.put(k.node(unreal.MaterialExpressionConstant, r=0.48), P.MP_ROUGHNESS)
    k.put(k.node(unreal.MaterialExpressionConstant, r=0.35), P.MP_SPECULAR)
    k.put(k.node(unreal.MaterialExpressionConstant3Vector, constant=LC(0, 1, 0, 1)), P.MP_NORMAL)
    k.put((strands, "R"), P.MP_OPACITY_MASK)
    return k.done()


def looks():
    """The materials, and each man's own of them."""
    strands = os.path.join(WORK, "Hair.png")
    if not FACE.draw_hair(strands, 1024):
        raise RuntimeError("the hair was not drawn")
    picture(strands, "T_FaceHair", "strands")
    skin(), eye(), under_lids(), teeth(), lashes(), hair()


def fresh(name, parent):
    path = "%s/Materials/%s" % (HOME, name)
    i = unreal.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, HOME + "/Materials", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(i, unreal.load_asset("%s/Materials/%s" % (HOME, parent)))
    return i


def linear(rgb):
    return LC(*[(c / 255.0) ** 2.2 for c in rgb], 1)


def heads(names):
    body = unreal.load_asset("/Game/Soldier/Meshes/SK_Body")
    if not body:
        raise RuntimeError("the soldier first: Tools/import_soldier.py")
    for name in names:
        f = FACES[name]
        of_skin, of_eye, of_hair = fresh("MI_%s_Skin" % name, "M_FaceSkin"), fresh("MI_%s_Eye" % name, "M_FaceEye"), fresh("MI_%s_Hair" % name, "M_FaceHair")
        for param, end in (("Colour", "D"), ("Relief", "N"), ("Kinds", "M")):
            MEL.set_material_instance_texture_parameter_value(of_skin, param, unreal.load_asset("%s/Textures/T_%s_%s" % (HOME, name, end)))
        MEL.set_material_instance_vector_parameter_value(of_eye, "IrisColour", LC(*f["eyes"], 1))
        old = name == "Hamad"
        MEL.set_material_instance_vector_parameter_value(of_hair, "HairColour", linear((34, 29, 26) if old else f["colour"]))
        MEL.set_material_instance_scalar_parameter_value(of_hair, "Grey", 0.72 if old else 0.0)
        for i in (of_skin, of_eye, of_hair):
            MEL.update_material_instance(i)
            EAL.save_loaded_asset(i)
        wish = unreal.WowHairWish()
        for k, v in dict(f["hair"], seed=f["skin"]["seed"]).items():
            wish.set_editor_property(k, v)
        path = "%s/SK_Head_%s" % (HOME, name)
        mesh = FACE.make_head(os.path.join(WORK, name + ".face"), body, path, HOME + "/SKEL_Head",
                              {"Skin": of_skin, "Eye": of_eye, "Hair": of_hair, "Shade": unreal.load_asset(HOME + "/Materials/M_FaceShade"),
                               "Teeth": unreal.load_asset(HOME + "/Materials/M_FaceTeeth"), "Lash": unreal.load_asset(HOME + "/Materials/M_FaceLash")}, MOVES, wish)
        if not mesh:
            raise RuntimeError("%s has no head" % name)
        EAL.save_loaded_asset(mesh, False)
        say("%s: %d vertices, %d moves" % (name, unreal.EditorSkeletalMeshLibrary.get_num_verts(mesh, 0) if hasattr(unreal, "EditorSkeletalMeshLibrary") else 0, len(MOVES)))
    EAL.save_asset(HOME + "/SKEL_Head", False)
    # What the game reads: all the heads there are.
    path = HOME + "/WowFaceSet"
    if EAL.does_asset_exist(path):
        faces = unreal.load_asset(path)
    else:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.WowFaceSet)
        faces = TOOLS.create_asset("WowFaceSet", HOME, unreal.WowFaceSet, factory)
    have = [unreal.load_asset("%s/SK_Head_%s" % (HOME, n)) for n in FACES if EAL.does_asset_exist("%s/SK_Head_%s" % (HOME, n))]
    faces.set_editor_property("heads", have)
    EAL.save_loaded_asset(faces, False)


def main():
    asked = sys.argv[1:]
    names = [n for n in FACES if n in asked] or list(FACES)
    steps = [s for s in ("skins", "looks", "heads") if s in asked] or ["skins", "looks", "heads"]
    if "skins" in steps:
        of_the_men(names)
    if "looks" in steps:
        looks()
    if "heads" in steps:
        heads(names)
    say("done: %s of %s" % (", ".join(steps), ", ".join(names)))


main()

"""Unreal takes the picture of every shop behind the glass (Tools/streets/indoors.py), lit by its own lamps and Lumen, from
EYE metres before its open front. Run in the editor by Tools/indoors.sh, which has made the shapes first; the pictures go to
unreal/Import/Indoors, and nothing stays in the project but the three sheets Tools/make_indoors.py makes of them:

    indoors.sh                the shapes, the pictures, the sheets
    import_indoors.py sheets  (a commandlet) the three sheets as the textures every shop front reads
                              (with "bare": the first is left as it is)"""

import json
import math
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
FROM = os.path.join(REPO, "unreal", "Import", "Indoors")
KEPT = os.path.join(HERE, "streets", "pictures")
for p in (HERE, os.path.join(HERE, "streets")):
    if p not in sys.path:
        sys.path.insert(0, p)
HOME = "/Game/IndoorsForAWhile"        # (taken away again when the pictures are taken)
EAL = unreal.EditorAssetLibrary
WARM = 70                             # how many times a shop is drawn before its picture is taken: Lumen's light comes in by and by


def say(text):
    unreal.log_warning("[streets] indoors: " + text)


def sheets():
    """The kept pictures, in the place of the first version's."""
    import city_materials as cm
    for name, file, kind in (("T_shop_rooms_2k", "shop_rooms.jpg", "colour"), ("T_shop_bare", "shop_bare.jpg", "colour"), ("T_shop_depth", "shop_depth.png", "plain")):
        if name != "T_shop_rooms_2k" or "bare" not in sys.argv:
            cm.bring(os.path.join(KEPT, file), "%s/%s" % (cm.TEXTURES, name), kind)
    if "materials" in sys.argv:
        # (The three that draw them, by themselves: what else they show keeps the pictures it has.)
        import import_fronts
        was = {k: EAL.load_asset("%s/%s" % (cm.MASTERS, cm.MASTER_NAMES[k])) for k in ("openings", "own_wares")}
        held = {k: {str(n): unreal.MaterialEditingLibrary.get_material_default_texture_parameter_value(m, n) for n in unreal.MaterialEditingLibrary.get_texture_parameter_names(m)} for k, m in was.items()}
        pick = lambda kind, slot: held[kind].get(slot)  # noqa: E731
        made = [cm.openings(pick), cm.wares(pick), import_fronts.glass()]
        say("made anew: " + ", ".join(m.get_name() for m in made))
    say("the shops' sheets are in")


def material():
    import street_materials as sm
    import city_materials as cm
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(FROM, "goods.png"), destination_path=HOME, destination_name="T_Goods", automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(HOME + "/T_Goods")
    t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_BC7)
    was, sm.HOME = sm.HOME, HOME
    try:
        g = sm.Graph("M_Goods")
        g.vertex_colour()
        g.uv()
        g.picture("Sheet", t, "colour")
        return g.finish("""FWowSurface S = (FWowSurface)0;
int Kind = WowLookOf(VA);
float3 C = Sheet.SampleGrad(WOW_CLAMP, Uv, Uvx, Uvy).rgb, L = WowLinear(VRgb);
// (Every number says that it is a float: a choice between two that do not is made in 64 bits, which Metal refuses.)
float Lit = Kind == 2 ? 1.2f : (Kind == 3 ? 4.0f : 12.0f);
S.Color = Kind < 2 ? C * L : L * 0.5f;
S.Rough = Kind == 0 ? 0.42f : 0.3f; S.Spec = 0.4f; S.AO = 1.0f; S.Normal = float3(0.0f, 0.0f, 1.0f);
S.Glow = Kind == 0 ? float3(0.0f, 0.0f, 0.0f) : (Kind == 1 ? C * 0.85f : L * Lit);""", tangent=True)
    finally:
        sm.HOME = was


class Taker:
    """One shop after another, a step each time the editor draws itself."""

    def __init__(self):
        import import_streets as st
        with open(os.path.join(FROM, "lamps.json"), encoding="utf-8") as f:
            self.plan = json.load(f)
        # (WOW_ONLY=bare, or indoors_08,bare_08: only those; the others' pictures are there.)
        self.names = sorted(n for n in self.plan["shops"] if n.startswith(tuple(os.environ.get("WOW_ONLY", "").split(","))))
        looks = dict(st.materials(), goods=material())
        # (Those of cloth and print stand still, and dry, in a room.)
        said = st.LIB.make_meshes(os.path.join(FROM, "indoors"), HOME, looks, st.surfaces(), [])
        say(said or "NO shapes were made")
        unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).new_level(HOME + "/Studio")
        self.actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
        w, d, h = self.plan["room"]
        eye = self.plan["eye"]
        wide = self.plan["picture"][0] * 2          # (made half as wide by the sheet: the lamps' soft shadows are grainy)
        # (The virtual shadow maps come out in tatters in a picture taken this way.)
        for order in ("r.Shadow.Virtual.Enable 0", "r.Shadow.MaxResolution 4096", "r.Shadow.TexelsPerPixelRectlight 4", "r.Shadow.RadiusThreshold 0", "r.Lumen.ScreenProbeGather.DownsampleFactor 8"):
            unreal.SystemLibrary.execute_console_command(None, order)
        self.film = unreal.RenderingLibrary.create_render_target2d(unreal.EditorLevelLibrary.get_editor_world(), wide, int(round(wide * h / w)), unreal.TextureRenderTargetFormat.RTF_RGBA8_SRGB)
        self.eye = self.actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-eye * 100, 0, h * 50), unreal.Rotator(0, 0, 0))
        c = self.capture = self.eye.capture_component2d
        c.set_editor_property("texture_target", self.film)
        c.set_editor_property("fov_angle", math.degrees(2 * math.atan(w / 2 / eye)))
        c.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_FINAL_COLOR_LDR)
        c.set_editor_property("capture_every_frame", False)
        c.set_editor_property("capture_on_movement", False)
        c.set_editor_property("always_persist_rendering_state", True)
        c.set_editor_property("show_flag_settings", [unreal.EngineShowFlagsSetting(show_flag_name=n, enabled=True) for n in ("AntiAliasing", "TemporalAA")])
        p = c.get_editor_property("post_process_settings")
        for k, v in dict(auto_exposure_method=unreal.AutoExposureMethod.AEM_MANUAL, auto_exposure_bias=EXPOSURE, auto_exposure_apply_physical_camera_exposure=False,
                         dynamic_global_illumination_method=unreal.DynamicGlobalIlluminationMethod.LUMEN, reflection_method=unreal.ReflectionMethod.LUMEN,
                         lumen_scene_detail=4.0, lumen_final_gather_quality=4.0, bloom_intensity=0.15, vignette_intensity=0.0, ambient_occlusion_intensity=0.6, film_slope=0.88, film_toe=0.55, color_saturation=unreal.Vector4(1.08, 1.08, 1.08, 1.0), color_contrast=unreal.Vector4(1.08, 1.08, 1.08, 1.0)).items():
            p.set_editor_property("override_" + k, True)
            p.set_editor_property(k, v)
        c.set_editor_property("post_process_settings", p)
        c.set_editor_property("post_process_blend_weight", 1.0)
        self.k, self.n, self.here = -1, 0, []
        self.handle = unreal.register_slate_post_tick_callback(self.step)

    def light(self, at, long_, wide, colour, power):
        x, y, z = at
        a = self.actors.spawn_actor_from_class(unreal.RectLight, unreal.Vector(y * 100, x * 100, z * 100), unreal.Rotator(0, -90, 0))
        c = a.rect_light_component
        c.set_mobility(unreal.ComponentMobility.MOVABLE)
        c.set_editor_property("intensity_units", unreal.LightUnits.CANDELAS)
        c.set_editor_property("intensity", 7.0 * power)
        c.set_editor_property("source_width", long_ * 100)
        c.set_editor_property("source_height", wide * 100)
        c.set_editor_property("attenuation_radius", 1400.0)
        c.set_light_color(unreal.LinearColor(*colour, 1.0))
        self.here.append(a)
        return a

    def step(self, _):
        try:
            self.next()
        except Exception as e:  # noqa: BLE001     (else it would say so for ever)
            unreal.log_error("[streets] indoors: %s" % e)
            self.end()

    def next(self):
        if self.k >= 0:
            self.capture.capture_scene()
            self.n += 1
            if self.n < WARM:
                return
            unreal.RenderingLibrary.export_render_target(unreal.EditorLevelLibrary.get_editor_world(), self.film, FROM, self.names[self.k] + ".png")
            say("%s taken" % self.names[self.k])
        for a in self.here:
            self.actors.destroy_actor(a)
        self.here = []
        self.k, self.n = self.k + 1, 0
        if self.k >= len(self.names):
            return self.end()
        name = self.names[self.k]
        shop = self.actors.spawn_actor_from_object(EAL.load_asset("%s/%s" % (HOME, name)), unreal.Vector(0, 0, 0))
        shop.static_mesh_component.set_mobility(unreal.ComponentMobility.MOVABLE)
        self.here.append(shop)
        w, d, h = self.plan["room"]
        for at, long_, wide, colour, power in self.plan["shops"][name]:
            # (A long lamp is several short ones: the shadow of one large light comes away from what throws it.)
            n = max(1, int(round(long_ / 0.45)))
            for k in range(n):
                self.light((at[0] + ((k + 0.5) / n - 0.5) * long_ * 0.75, at[1], at[2]), 0.12, 0.08, colour, power / n)
        # The day that comes in from the street.
        day = self.light((0, -0.9, 1.7), w, h, (0.86, 0.93, 1.0), 0.55)
        day.set_actor_rotation(unreal.Rotator(0, -8, 0), False)
        day.rect_light_component.set_cast_shadows(False)          # (it would throw every lantern on the ceiling)

    def end(self):
        unreal.unregister_slate_post_tick_callback(self.handle)
        unreal.SystemLibrary.quit_editor()


EXPOSURE = 0.25

if __name__ == "__main__":
    if "sheets" in sys.argv[1:]:
        sheets()
    else:
        TAKER = Taker()

// The Godot game's Riyadh district (data/maps/riyadh.json, the same OpenStreetMap footprints and
// heights) built in Unity URP, for a side by side look against the Godot version: walls with the
// same plaster texture (Poly Haven clay_plaster), a parapet round each flat roof, dark recessed
// windows on the Najdi spacing (CityMap.WINDOWS["najdi"]), sand ground, the same noon sky
// (qwantani_noon_puresky), a sun 49.6 degrees up, and the camera where tools/look_shot.gd puts its
// "street" view.
//   Unity -batchmode -force-glcore -projectPath unity -executeMethod WoW.RiyadhStreet.BuildAndShoot -shot <png> -quit
// Godot is right-handed and Unity left-handed: a Godot point (x, y, z) is Unity (x, y, -z).
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace WoW
{
    public static class RiyadhStreet
    {
        const string ScenePath = "Assets/Scenes/RiyadhStreet.unity";
        const string Tex = "Assets/Imported/Textures/";
        const float Parapet = 0.7f;
        // Najdi windows: width, height, sill, spacing (city_map.gd WINDOWS).
        const float WinW = 0.7f, WinH = 0.8f, WinSill = 1.5f, WinGap = 3.6f;
        // tools/look_shot.gd's "street" view, Godot coordinates and yaw (degrees).
        static readonly Vector3 GodotEye = new Vector3(-178.9f, 1.62f, -166.6f);
        const float GodotYaw = -133f;

        [MenuItem("WoW/Build Riyadh street")]
        public static void Build()
        {
            var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            var json = File.ReadAllText(Path.Combine(Application.dataPath, "../../data/maps/riyadh.json"));
            var data = (Dictionary<string, object>)MiniJson.Parse(json);

            var wall = Lit("Wall", "clay_plaster", 2.2f, new Color(1f, 1f, 1f));
            var sand = Lit("Sand", "gravelly_sand", 2.5f, Color.white);
            var glass = new Material(Shader.Find("Universal Render Pipeline/Lit")) { name = "Window" };
            glass.SetColor("_BaseColor", new Color(0.09f, 0.08f, 0.07f));
            glass.SetFloat("_Smoothness", 0.35f);
            AssetDatabase.CreateAsset(glass, "Assets/Imported/Window.mat");

            var city = new GameObject("Riyadh");
            int n = 0;
            foreach (var bo in (List<object>)data["buildings"])
            {
                var b = (Dictionary<string, object>)bo;
                var poly = new List<Vector2>();
                foreach (var p in (List<object>)b["poly"])
                {
                    var q = (List<object>)p;
                    poly.Add(new Vector2(F(q[0]), -F(q[1])));
                }
                if (poly.Count < 3) continue;
                float h = F(b["height"]);
                string kind = (string)b["kind"];
                var go = new GameObject("B" + n++);
                go.transform.SetParent(city.transform);
                // One mesh a building, its windows a second part (as Godot's CityMap merges them: as
                // thousands of separate boxes a render took 5 s here, without them 34 ms).
                go.AddComponent<MeshFilter>().sharedMesh = Extrude(poly, h, kind != "mosque", !HasArg("-nowindows"));
                go.AddComponent<MeshRenderer>().sharedMaterials = new[] { wall, glass };
                go.AddComponent<MeshCollider>();
                go.isStatic = true;
            }

            var ground = GameObject.CreatePrimitive(PrimitiveType.Plane);
            ground.name = "Ground";
            ground.transform.localScale = new Vector3(120f, 1f, 120f);
            ground.GetComponent<MeshRenderer>().sharedMaterial = sand;
            // The Plane's UVs run 0..1 over its 1,200 m: one tile every 2.5 m.
            sand.SetTextureScale("_BaseMap", new Vector2(480f, 480f));
            ground.isStatic = true;

            // The sun: 49.6 degrees up (the noon panorama's), from the south-west.
            var sun = new GameObject("Sun").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.color = new Color(1f, 0.94f, 0.86f);
            sun.intensity = 2.2f;
            sun.shadows = LightShadows.Soft;
            sun.transform.rotation = Quaternion.Euler(49.6f, 215f, 0f);
            RenderSettings.sun = sun;
            // Shadows out to 250 m in 4 cascades (the URP asset's default is shorter).
            if (GraphicsSettings.currentRenderPipeline is UniversalRenderPipelineAsset urp)
            {
                urp.shadowDistance = 250f;
                urp.shadowCascadeCount = 4;
                EditorUtility.SetDirty(urp);
                Debug.Log($"RIYADH shadows: main light {urp.supportsMainLightShadows}, distance {urp.shadowDistance}");
            }

            var sky = new Material(Shader.Find("Skybox/Panoramic")) { name = "NoonSky" };
            sky.SetTexture("_MainTex", AssetDatabase.LoadAssetAtPath<Texture>("Assets/Imported/Sky/qwantani_noon_puresky_2k.hdr"));
            sky.SetFloat("_Exposure", 1.1f);
            AssetDatabase.CreateAsset(sky, "Assets/Imported/NoonSky.mat");
            RenderSettings.skybox = sky;
            RenderSettings.ambientMode = AmbientMode.Skybox;
            RenderSettings.ambientIntensity = 1f;
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Exponential;
            RenderSettings.fogColor = new Color(0.85f, 0.8f, 0.71f);
            RenderSettings.fogDensity = 0.0016f;

            var volume = new GameObject("Post").AddComponent<Volume>();
            volume.isGlobal = true;
            var profile = ScriptableObject.CreateInstance<VolumeProfile>();
            var tone = profile.Add<Tonemapping>(true);
            tone.mode.Override(TonemappingMode.ACES);
            var bloom = profile.Add<Bloom>(true);
            bloom.intensity.Override(0.25f);
            bloom.threshold.Override(1.1f);
            var col = profile.Add<ColorAdjustments>(true);
            col.postExposure.Override(0.15f);
            col.contrast.Override(8f);
            col.saturation.Override(6f);
            var vig = profile.Add<Vignette>(true);
            vig.intensity.Override(0.18f);
            AssetDatabase.CreateAsset(profile, "Assets/Imported/RiyadhPost.asset");
            volume.sharedProfile = profile;

            var cam = new GameObject("Camera").AddComponent<Camera>();
            cam.tag = "MainCamera";
            cam.transform.position = new Vector3(GodotEye.x, GodotEye.y, -GodotEye.z);
            float y = GodotYaw * Mathf.Deg2Rad;
            var fwd = new Vector3(-Mathf.Sin(y), 0f, Mathf.Cos(y));
            cam.transform.rotation = Quaternion.LookRotation(fwd);
            // Godot's 90 degrees across a 16:9 view.
            cam.fieldOfView = 2f * Mathf.Atan(Mathf.Tan(45f * Mathf.Deg2Rad) * 9f / 16f) * Mathf.Rad2Deg;
            cam.farClipPlane = 900f;
            var extra = cam.gameObject.AddComponent<UniversalAdditionalCameraData>();
            // (-post: the post-processing on. Off by default for now: each effect's shaders compile
            // for OpenGL on first use, which on this Mac's 2015 GPU took over 25 min.)
            extra.renderPostProcessing = HasArg("-post");
            extra.antialiasing = HasArg("-post") ? AntialiasingMode.SubpixelMorphologicalAntiAliasing : AntialiasingMode.None;

            EditorSceneManager.SaveScene(scene, ScenePath);
            Debug.Log($"RIYADH built {n} buildings ({Object.FindObjectsByType<MeshRenderer>(FindObjectsSortMode.None).Length} renderers) into {ScenePath}");
        }

        public static void BuildAndShoot()
        {
            Build();
            string shot = Arg("-shot", Path.Combine(Application.dataPath, "../riyadh_street.png"));
            var cam = Camera.main;
            var rt = new RenderTexture(1280, 720, 24, RenderTextureFormat.ARGB32) { antiAliasing = 1 };
            cam.targetTexture = rt;
            // A few renders first: the first frames still set up shadows and the sky's lighting.
            for (int i = 0; i < 2; i++) cam.Render();
            var t0 = System.Diagnostics.Stopwatch.StartNew();
            const int frames = 5;
            for (int i = 0; i < frames; i++) cam.Render();
            RenderTexture.active = rt;
            var img = new Texture2D(1280, 720, TextureFormat.RGB24, false);
            img.ReadPixels(new Rect(0, 0, 1280, 720), 0, 0);
            img.Apply();
            File.WriteAllBytes(shot, img.EncodeToPNG());
            Debug.Log($"RIYADH shot {shot} ({t0.ElapsedMilliseconds / (float)frames:F1} ms a render, on {SystemInfo.graphicsDeviceName}, {SystemInfo.graphicsDeviceType})");
            cam.targetTexture = null;
            // Opened with a window (not -batchmode: there OpenGL renders stalled), it closes itself.
            if (!Application.isBatchMode) EditorApplication.Exit(0);
        }

        static bool HasArg(string name) => System.Array.IndexOf(System.Environment.GetCommandLineArgs(), name) >= 0;

        static string Arg(string name, string fallback)
        {
            var a = System.Environment.GetCommandLineArgs();
            for (int i = 0; i < a.Length - 1; i++)
                if (a[i] == name) return a[i + 1];
            return fallback;
        }

        static float F(object o) => System.Convert.ToSingle(o, System.Globalization.CultureInfo.InvariantCulture);

        // A URP Lit material from a Poly Haven set, tiled every `metres` (the walls' UVs are metres).
        static Material Lit(string name, string set, float metres, Color tint)
        {
            var m = new Material(Shader.Find("Universal Render Pipeline/Lit")) { name = name };
            m.SetTexture("_BaseMap", Load(set + "_diff_2k.jpg", false));
            m.SetColor("_BaseColor", tint);
            var nor = Load(set + "_nor_gl_2k.jpg", true);
            if (nor) { m.SetTexture("_BumpMap", nor); m.EnableKeyword("_NORMALMAP"); }
            var ao = Load(set + "_ao_2k.jpg", false, true);
            if (ao) { m.SetTexture("_OcclusionMap", ao); m.EnableKeyword("_OCCLUSIONMAP"); }
            m.SetFloat("_Smoothness", 0.08f);
            m.mainTextureScale = new Vector2(1f / metres, 1f / metres);
            m.SetTextureScale("_BaseMap", new Vector2(1f / metres, 1f / metres));
            AssetDatabase.CreateAsset(m, "Assets/Imported/" + name + ".mat");
            return m;
        }

        static Texture2D Load(string file, bool normal, bool linear = false)
        {
            string path = Tex + file;
            var imp = AssetImporter.GetAtPath(path) as TextureImporter;
            if (imp == null) return null;
            if (normal && imp.textureType != TextureImporterType.NormalMap) { imp.textureType = TextureImporterType.NormalMap; imp.SaveAndReimport(); }
            if (linear && imp.sRGBTexture) { imp.sRGBTexture = false; imp.SaveAndReimport(); }
            return AssetDatabase.LoadAssetAtPath<Texture2D>(path);
        }

        // Walls round `poly` (x, z in Unity) up to h, wound to face out whichever way the outline
        // runs; a flat roof; with a parapet, the walls go PARAPET higher with an inner face.
        static Mesh Extrude(List<Vector2> poly, float h, bool parapet, bool windows)
        {
            if (SignedArea(poly) < 0f) poly.Reverse();
            var v = new List<Vector3>(); var uv = new List<Vector2>(); var tri = new List<int>();
            float top = h + (parapet ? Parapet : 0f);
            float along = 0f;
            for (int i = 0; i < poly.Count; i++)
            {
                var a = poly[i]; var c = poly[(i + 1) % poly.Count];
                float len = Vector2.Distance(a, c);
                Quad(v, uv, tri, new Vector3(c.x, 0, c.y), new Vector3(a.x, 0, a.y), new Vector3(a.x, top, a.y), new Vector3(c.x, top, c.y), along, len, top);
                if (parapet)
                {
                    // The parapet's inside, a little in, facing the roof.
                    var n = Inward(a, c) * 0.25f;
                    Quad(v, uv, tri, new Vector3(a.x + n.x, h, a.y + n.y), new Vector3(c.x + n.x, h, c.y + n.y), new Vector3(c.x + n.x, top, c.y + n.y), new Vector3(a.x + n.x, top, a.y + n.y), along, len, Parapet);
                }
                along += len;
            }
            var roof = Triangulate(poly);
            int b0 = v.Count;
            foreach (var p in poly) { v.Add(new Vector3(p.x, h, p.y)); uv.Add(p); }
            for (int i = 0; i < roof.Count; i += 3) { tri.Add(b0 + roof[i]); tri.Add(b0 + roof[i + 2]); tri.Add(b0 + roof[i + 1]); }
            if (parapet) Crenellate(v, uv, tri, poly, h + Parapet);
            var win = new List<int>();
            if (windows) Windows(v, uv, win, poly, h);
            var m = new Mesh { indexFormat = IndexFormat.UInt32, subMeshCount = 2 };
            m.SetVertices(v); m.SetUVs(0, uv); m.SetTriangles(tri, 0); m.SetTriangles(win, 1);
            m.RecalculateNormals(); m.RecalculateTangents(); m.RecalculateBounds();
            return m;
        }

        static void Quad(List<Vector3> v, List<Vector2> uv, List<int> tri, Vector3 p0, Vector3 p1, Vector3 p2, Vector3 p3, float u0, float w, float h)
        {
            int b = v.Count;
            v.Add(p0); v.Add(p1); v.Add(p2); v.Add(p3);
            uv.Add(new Vector2(u0 + w, p0.y)); uv.Add(new Vector2(u0, p1.y)); uv.Add(new Vector2(u0, p2.y)); uv.Add(new Vector2(u0 + w, p3.y));
            tri.Add(b); tri.Add(b + 1); tri.Add(b + 2); tri.Add(b); tri.Add(b + 2); tri.Add(b + 3);
        }

        static Vector2 Inward(Vector2 a, Vector2 c)
        {
            var d = (c - a).normalized;
            return new Vector2(-d.y, d.x);
        }

        // Dark windows standing a hand out from each wall long enough, every WinGap metres, a row per
        // 3.4 m floor; boxes into `tri` (the mesh's second part).
        static void Windows(List<Vector3> v, List<Vector2> uv, List<int> tri, List<Vector2> poly, float h)
        {
            int floors = Mathf.Max(1, Mathf.FloorToInt(h / 3.4f));
            for (int i = 0; i < poly.Count; i++)
            {
                var a = poly[i]; var c = poly[(i + 1) % poly.Count];
                float len = Vector2.Distance(a, c);
                int count = Mathf.FloorToInt((len - 1f) / WinGap);
                if (count < 1) continue;
                var d = (c - a) / len;
                var o = -Inward(a, c);
                for (int f = 0; f < floors; f++)
                {
                    float y0 = f * (h / floors) + WinSill;
                    if (y0 + WinH > h - 0.3f) break;
                    for (int k = 0; k < count; k++)
                    {
                        var at = a + d * ((k + 0.5f) / count * len);
                        Box(v, uv, tri, new Vector3(at.x, y0 + WinH * 0.5f, at.y), new Vector3(d.x, 0, d.y), new Vector3(o.x, 0, o.y), new Vector3(WinW, WinH, 0.12f));
                    }
                }
            }
        }

        // The Najdi parapet's teeth: small blocks every 0.9 m along the roof's edge.
        static void Crenellate(List<Vector3> v, List<Vector2> uv, List<int> tri, List<Vector2> poly, float top)
        {
            for (int i = 0; i < poly.Count; i++)
            {
                var a = poly[i]; var c = poly[(i + 1) % poly.Count];
                float len = Vector2.Distance(a, c);
                var d = (c - a) / len;
                var inn = Inward(a, c);
                for (float t = 0.45f; t < len - 0.2f; t += 0.9f)
                {
                    var at = a + d * t + inn * 0.12f;
                    Box(v, uv, tri, new Vector3(at.x, top + 0.22f, at.y), new Vector3(d.x, 0, d.y), new Vector3(-inn.x, 0, -inn.y), new Vector3(0.4f, 0.44f, 0.24f));
                }
            }
        }

        // A box centred at `c`, `u` along its width, `o` out of its face, `s` its size.
        static void Box(List<Vector3> v, List<Vector2> uv, List<int> tri, Vector3 c, Vector3 u, Vector3 o, Vector3 s)
        {
            var up = Vector3.up;
            Vector3 hu = u * s.x * 0.5f, hv = up * s.y * 0.5f, ho = o * s.z * 0.5f;
            // Six faces, each wound to face out (Unity: clockwise seen from outside).
            Face(v, uv, tri, c + ho, hu, hv, s.x, s.y);
            Face(v, uv, tri, c - ho, -hu, hv, s.x, s.y);
            Face(v, uv, tri, c + hu, -ho, hv, s.z, s.y);
            Face(v, uv, tri, c - hu, ho, hv, s.z, s.y);
            Face(v, uv, tri, c + hv, hu, -ho, s.x, s.z);
            Face(v, uv, tri, c - hv, hu, ho, s.x, s.z);
        }

        static void Face(List<Vector3> v, List<Vector2> uv, List<int> tri, Vector3 c, Vector3 r, Vector3 up, float w, float h)
        {
            int b = v.Count;
            v.Add(c - r - up); v.Add(c - r + up); v.Add(c + r + up); v.Add(c + r - up);
            uv.Add(new Vector2(0, 0)); uv.Add(new Vector2(0, h)); uv.Add(new Vector2(w, h)); uv.Add(new Vector2(w, 0));
            tri.Add(b); tri.Add(b + 1); tri.Add(b + 2); tri.Add(b); tri.Add(b + 2); tri.Add(b + 3);
        }

        static float SignedArea(List<Vector2> p)
        {
            float s = 0f;
            for (int i = 0; i < p.Count; i++) { var a = p[i]; var b = p[(i + 1) % p.Count]; s += a.x * b.y - b.x * a.y; }
            return s * 0.5f;
        }

        // Ear clipping for a simple polygon wound counter-clockwise (x, z).
        static List<int> Triangulate(List<Vector2> p)
        {
            var idx = new List<int>(); for (int i = 0; i < p.Count; i++) idx.Add(i);
            var tris = new List<int>();
            int guard = 0;
            while (idx.Count > 3 && guard++ < 10000)
            {
                bool clipped = false;
                for (int i = 0; i < idx.Count; i++)
                {
                    int a = idx[(i + idx.Count - 1) % idx.Count], b = idx[i], c = idx[(i + 1) % idx.Count];
                    if (Cross(p[a], p[b], p[c]) <= 0f) continue;
                    bool inside = false;
                    foreach (int j in idx)
                        if (j != a && j != b && j != c && InTri(p[j], p[a], p[b], p[c])) { inside = true; break; }
                    if (inside) continue;
                    tris.Add(a); tris.Add(b); tris.Add(c);
                    idx.RemoveAt(i);
                    clipped = true;
                    break;
                }
                if (!clipped) break;
            }
            if (idx.Count == 3) { tris.Add(idx[0]); tris.Add(idx[1]); tris.Add(idx[2]); }
            return tris;
        }

        static float Cross(Vector2 a, Vector2 b, Vector2 c) => (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);

        static bool InTri(Vector2 p, Vector2 a, Vector2 b, Vector2 c) => Cross(a, b, p) >= 0f && Cross(b, c, p) >= 0f && Cross(c, a, p) >= 0f;
    }
}

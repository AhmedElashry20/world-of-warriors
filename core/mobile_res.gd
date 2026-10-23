class_name MobileRes
extends RefCounted
## On phones, the half-size copy of a 2K texture or sky (`*_1k.*` next to `*_2k.*`, made by
## tools/make_mobile_textures.py); elsewhere the path as given. The Android export leaves the
## 2K files out, so every load of one goes through here.


static func pick(path: String) -> String:
	return pick_for(path, OS.has_feature("mobile"))


static func pick_for(path: String, mobile: bool) -> String:
	if not mobile or not path.contains("_2k."):
		return path
	var small := path.replace("_2k.", "_1k.")
	return small if ResourceLoader.exists(small) else path

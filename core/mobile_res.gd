class_name MobileRes
extends RefCounted
## On phones, the half-size copy of a 2K texture or sky (`*_1k.*` next to `*_2k.*`, made by
## tools/make_mobile_textures.py); elsewhere the path as given when the file is there, else the
## half-size one. The Android and server exports leave the 2K files out, so every load of one goes
## through here.


static func pick(path: String) -> String:
	return pick_for(path, OS.has_feature("mobile"))


static func pick_for(path: String, mobile: bool) -> String:
	if not path.contains("_2k."):
		return path
	# (Elsewhere too when the 2K file is not there: the server's build leaves them out as well.)
	if not mobile and ResourceLoader.exists(path):
		return path
	var small := path.replace("_2k.", "_1k.")
	return small if ResourceLoader.exists(small) else path

extends SceneTree
## Where the sun is in each sky panorama: the brightest spot (after a blur, so a single hot pixel
## does not win), as panorama UV, elevation and azimuth, and its colour. Used to place the sun
## light on the sun drawn in the sky.
##   godot --headless --path . --script res://tools/hdri_sun.gd -- assets/hdri/a.hdr ...


func _initialize() -> void:
	for path in OS.get_cmdline_user_args():
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://" + path))
		if img == null:
			print("%s: could not load" % path)
			continue
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBF)
		img.resize(512, 256, Image.INTERPOLATE_BILINEAR)
		var best := -1.0
		var at := Vector2i.ZERO
		var mean := 0.0
		for y in 128:
			for x in 512:
				var c := img.get_pixel(x, y)
				var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
				mean += l
				if l > best:
					best = l
					at = Vector2i(x, y)
		var u := (at.x + 0.5) / 512.0
		var v := (at.y + 0.5) / 256.0
		var c := img.get_pixel(at.x, at.y)
		print("%s: sun uv (%.3f, %.3f) elevation %.1f deg, peak %.1f, sky mean %.3f, colour %s" % [path, u, v, 90.0 - v * 180.0, best, mean / (128 * 512), c / maxf(c.r, maxf(c.g, c.b))])
	quit()

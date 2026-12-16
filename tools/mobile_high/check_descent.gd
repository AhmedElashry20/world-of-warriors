extends SceneTree
const CameraCurve = preload("res://scenes/range/descent_view.gd")
func _initialize() -> void:
	var ok := true
	for fps: int in [30,60,120]:
		var dt := 1.0/fps
		var distance := 1.0
		var peak := 1.0
		for i in range(fps*3):
			distance = CameraCurve.update(distance,true,false,1.0-(i+1)*dt/1.6,dt)
			peak = maxf(distance,peak)
		ok = ok and peak>3.4 and peak<=4.0 and absf(distance-2.0)<0.001
		var first := CameraCurve.update(distance,false,true,0.0,dt)
		ok = ok and first>distance and first-distance<0.13
		for i in range(fps):
			distance = CameraCurve.update(distance,false,true,0.0,dt)
		ok = ok and absf(distance-2.6)<0.002
		for i in range(fps):
			distance = CameraCurve.update(distance,false,false,0.0,dt)
		ok = ok and absf(distance-1.0)<0.001
		print(fps," fps, canopy initial change ",first-2.0," final ",distance)
	quit(0 if ok else 1)

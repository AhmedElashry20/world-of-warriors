class_name AppPause
extends Node
## The phone taking the player out of the match (a call, another app, the lock button) and giving
## them back. Going: everything held is let go (a finger's release never comes to an app that is not
## in front: the soldier ran on or kept firing on the way back), the microphone stops, and what is
## only written now and then is written, as Android may end an app in the background without a word.
## A match on this phone with nobody else in it then waits, with the match menu up, until the player
## presses Resume. A match with other people cannot wait: it goes on, as every online match does.

var session: Node
## The match is stopped, waiting for the player to come back (holds the scene tree's pause).
var holding := false


func _init() -> void:
	name = "AppPause"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			step_away()
			ProblemReport.away(true)
		NOTIFICATION_APPLICATION_RESUMED:
			ProblemReport.away(false)
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			# A phone's call screen or notification shade over the game. (On a computer another window
			# in front is ordinary, and the engine lets go of the held keys itself.)
			if OS.has_feature("mobile"):
				step_away()
		NOTIFICATION_EXIT_TREE:
			release()


## The player is gone from the screen.
func step_away() -> void:
	if session == null:
		return
	var touch: TouchControls = session.get("touch")
	if touch:
		touch.release_all()
	var mic: VoiceMic = session.get("voice_mic")
	if mic:
		mic.touch_talk(-1)
	session.keep_now()
	if not holding and session.can_wait():
		holding = true
		(Engine.get_main_loop() as SceneTree).paused = true
		session.show_waiting()


## The match goes on (Resume, Back, or leaving it).
func release() -> void:
	if not holding:
		return
	holding = false
	(Engine.get_main_loop() as SceneTree).paused = false


## Someone joining while it waits (the network still answers): it is their match too.
func _process(_dt: float) -> void:
	if holding and not session.can_wait():
		release()

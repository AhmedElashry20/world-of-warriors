class_name LifeBody
extends Node3D
## The life-mode player's body: a real person (a Microsoft Rocketbox avatar with motion-capture
## walking, running and sitting, as the townspeople and soldiers of the city districts) instead of
## the block figure (CharacterModel) it replaces. The same calls as CharacterModel, so the player
## drives it the same way. Seen from the first-person view it is hidden (its meshes are on
## CharacterModel.HEAD_LAYER, which that camera leaves out).

## Rocketbox men, picked by the character's skin tone (index 0, the lightest, to 5, the darkest):
## only the young ones (the character is 18; male_adult_03 and _05 are grey-haired men, seen with
## tools/avatar_lineup.gd).
const AVATARS := ["male_adult_08", "male_adult_01", "male_adult_02", "male_adult_08", "male_adult_04", "male_adult_04"]

## The player's running speed (m/s): animate() gets the gait as a share of it.
var run_speed := 4.2
var _person: SoldierModel


func apply_appearance(look: Dictionary) -> void:
	if _person:
		_person.queue_free()
	_person = SoldierModel.new()
	_person.avatar_name = AVATARS[clampi(int(look.get("skin_tone", 2)), 0, AVATARS.size() - 1)]
	_person.armed = false
	_person.crouchable = true
	add_child(_person)
	for mi: MeshInstance3D in _person.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 1 << (CharacterModel.HEAD_LAYER - 1)


## As CharacterModel.animate: `move` is the gait (ground speed / run speed), `crouch` 0..1, `sit` 1
## when resting, `strike` the punch's progress (0..1, 0 when not striking). The walk phase is the
## clip's own.
func animate(_phase: float, move: float, crouch: float, sit: float, strike: float) -> void:
	if _person == null:
		return
	_person.act(move * run_speed, "sit" if sit > 0.5 else "move")
	_person.crouch_amount(0.0 if sit > 0.5 else crouch)
	_person.punch(strike)

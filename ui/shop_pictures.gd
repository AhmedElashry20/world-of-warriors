class_name ShopPictures
extends RefCounted
## The store's pictures (tools/shop_pictures.gd renders them: each look on the real soldier or gun):
## one small file a look, read when its card is shown and kept until the store or the wardrobe is
## left (forget: all of them together are some 30 MB of a phone's memory).

const DIR := "res://assets/shop/%s.webp"
static var _made := {}


## The file's name for a grant ("set:falcon" as "set-falcon").
static func file_of(grant: String) -> String:
	return grant.replace(":", "-")


## The picture of what `grant` gives; null when there is none (the card then draws its colours).
static func of(grant: String) -> Texture2D:
	if not _made.has(grant):
		var path := DIR % file_of(grant)
		_made[grant] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _made[grant]


static func forget() -> void:
	_made.clear()

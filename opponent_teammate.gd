extends "res://scenes/players/opponent.gd"


func _ready() -> void:

	# Red #5 always wears number 5 and starts on his kick-off spot,
	# even if this scene forgot to set them. All other behaviour comes
	# from the shared red script scenes/players/opponent.gd.
	if shirt_number <= 0:
		shirt_number = 5

	if global_position.length() < 10.0:
		global_position = Vector2(1320.0, 480.0)

	super._ready()


extends Camera2D

const CLOSE_ZOOM := 0.9
const FAR_ZOOM := 0.62

const ZOOM_START_DISTANCE := 150.0
const ZOOM_MAX_DISTANCE := 550.0
const ZOOM_SMOOTHNESS := 3.0

@onready var player: CharacterBody2D = get_parent()
@onready var ball: RigidBody2D = get_node("../../ball")


func _ready() -> void:
	enabled = true

	# Running track boundaries
	limit_left = -230
	limit_top = -230
	limit_right = 2030
	limit_bottom = 1330

	zoom = Vector2(CLOSE_ZOOM, CLOSE_ZOOM)


func _process(delta: float) -> void:
	var distance := player.global_position.distance_to(
		ball.global_position
	)

	var zoom_factor := clampf(
		(distance - ZOOM_START_DISTANCE) /
		(ZOOM_MAX_DISTANCE - ZOOM_START_DISTANCE),
		0.0,
		1.0
	)

	var target_zoom := lerpf(
		CLOSE_ZOOM,
		FAR_ZOOM,
		zoom_factor
	)

	var smooth_factor := 1.0 - exp(-ZOOM_SMOOTHNESS * delta)

	zoom = zoom.lerp(
		Vector2(target_zoom, target_zoom),
		smooth_factor
	)

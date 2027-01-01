extends Control

var direction := Vector2.ZERO
var is_dragging := false

const MAX_DISTANCE := 65.0
const OUTER_RADIUS := 110.0
const KNOB_RADIUS := 34.0

func _ready() -> void:
	size = Vector2(220, 220)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		is_dragging = event.pressed

		if is_dragging:
			update_joystick(event.position)
		else:
			reset_joystick()

	elif event is InputEventScreenDrag and is_dragging:
		update_joystick(event.position)

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			is_dragging = event.pressed

			if is_dragging:
				update_joystick(event.position)
			else:
				reset_joystick()

	elif event is InputEventMouseMotion and is_dragging:
		update_joystick(event.position)


func update_joystick(input_position: Vector2) -> void:
	var center := size / 2.0
	var offset := input_position - center

	offset = offset.limit_length(MAX_DISTANCE)

	direction = offset / MAX_DISTANCE
	queue_redraw()


func reset_joystick() -> void:
	direction = Vector2.ZERO
	is_dragging = false
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0

	draw_circle(
		center,
		OUTER_RADIUS,
		Color("#33333380")
	)

	draw_arc(
		center,
		OUTER_RADIUS,
		0,
		TAU,
		64,
		Color("#FFFFFF55"),
		2.0
	)

	draw_circle(
		center + direction * MAX_DISTANCE,
		KNOB_RADIUS,
		Color("#FFFFFFCC")
	)

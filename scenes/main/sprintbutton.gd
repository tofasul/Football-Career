extends Control

var is_pressed := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		is_pressed = event.pressed
		queue_redraw()
		accept_event()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			is_pressed = event.pressed
			queue_redraw()
			accept_event()

func _draw() -> void:
	var center := size / 2.0
	var color := Color("#2475E8") if not is_pressed else Color("#1550A8")

	draw_circle(center, 75.0, color)
	draw_arc(center, 75.0, 0.0, TAU, 64, Color.WHITE, 3.0)

	draw_string(
		ThemeDB.fallback_font,
		center + Vector2(-34, 7),
		"SPRINT",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		20,
		Color.WHITE
	)

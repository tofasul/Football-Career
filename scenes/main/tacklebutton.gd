
extends Control

var tackle_requested := false
var is_pressed := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 10
	queue_redraw()


func _gui_input(event: InputEvent) -> void:

	if event is InputEventScreenTouch:

		if event.pressed:
			is_pressed = true
		else:
			if is_pressed:
				tackle_requested = true

			is_pressed = false

	elif event is InputEventMouseButton:

		if event.button_index == MOUSE_BUTTON_LEFT:

			if event.pressed:
				is_pressed = true
			else:
				if is_pressed:
					tackle_requested = true

				is_pressed = false

	queue_redraw()


func consume_tackle() -> bool:

	if tackle_requested:
		tackle_requested = false
		return true

	return false


func _draw() -> void:

	var center := size / 2.0
	var radius := minf(size.x, size.y) * 0.44

	var button_color := Color("#D93636")

	if is_pressed:
		button_color = Color("#922B2B")

	draw_circle(
		center,
		radius,
		button_color
	)

	draw_arc(
		center,
		radius,
		0.0,
		TAU,
		48,
		Color.WHITE,
		2.0
	)

	var label := "TACKLE"
	var font_size := 15

	var text_size := ThemeDB.fallback_font.get_string_size(
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)

	draw_string(
		ThemeDB.fallback_font,
		center - Vector2(text_size.x / 2.0, -5.0),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color.WHITE
	)

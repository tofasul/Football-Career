
extends Control

const BUTTON_RADIUS := 65.0
const BUTTON_COLOR := Color("#D93636")
const PRESSED_COLOR := Color("#922222")
const TEXT_COLOR := Color.WHITE

var is_pressed: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var color := PRESSED_COLOR if is_pressed else BUTTON_COLOR

	# Shadow
	draw_circle(
		center + Vector2(0, 5),
		BUTTON_RADIUS,
		Color(0, 0, 0, 0.25)
	)

	# Button background
	draw_circle(
		center,
		BUTTON_RADIUS,
		color
	)

	# Outer border
	draw_arc(
		center,
		BUTTON_RADIUS,
		0.0,
		TAU,
		64,
		Color.WHITE,
		3.0
	)

	# SHOOT text
	var font := ThemeDB.fallback_font
	var font_size := 20
	var text := "SHOOT"

	var text_size := font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)

	draw_string(
		font,
		center - Vector2(text_size.x / 2.0, -font_size / 3.0),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		TEXT_COLOR
	)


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


extends Control

const BUTTON_RADIUS := 65.0
const FLICK_THRESHOLD := 35.0
const MAX_CHARGE_TIME := 1.5

const BUTTON_COLOR := Color("#2475E8")
const PRESSED_COLOR := Color("#1555A8")
const THROUGH_COLOR := Color("#E5A000")

var is_pressed := false
var is_through_pass := false
var charge_time := 0.0
var just_released := false

var touch_start_position := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func _process(delta: float) -> void:
	if is_pressed:
		charge_time = minf(
			charge_time + delta,
			MAX_CHARGE_TIME
		)

		queue_redraw()


func _draw() -> void:
	var center := size / 2.0

	var color := BUTTON_COLOR

	if is_pressed:
		color = PRESSED_COLOR

	if is_through_pass:
		color = THROUGH_COLOR

	draw_circle(
		center + Vector2(0, 5),
		BUTTON_RADIUS,
		Color(0, 0, 0, 0.25)
	)

	draw_circle(
		center,
		BUTTON_RADIUS,
		color
	)

	draw_arc(
		center,
		BUTTON_RADIUS,
		0.0,
		TAU,
		64,
		Color.WHITE,
		3.0
	)

	var font := ThemeDB.fallback_font
	var font_size := 20
	var text := "THROUGH" if is_through_pass else "PASS"

	var text_size := font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)

	draw_string(
		font,
		center - Vector2(
			text_size.x / 2.0,
			-font_size / 3.0
		),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color.WHITE
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			start_gesture(event.position)
		else:
			end_gesture()

		accept_event()

	elif event is InputEventScreenDrag:
		if is_pressed:
			check_flick(event.position)
			accept_event()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				start_gesture(event.position)
			else:
				end_gesture()

			accept_event()

	elif event is InputEventMouseMotion:
		if is_pressed and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			check_flick(event.position)


func start_gesture(position: Vector2) -> void:
	is_pressed = true
	is_through_pass = false
	charge_time = 0.0
	just_released = false

	touch_start_position = position

	queue_redraw()


func check_flick(position: Vector2) -> void:
	var downward_distance := position.y - touch_start_position.y

	if downward_distance >= FLICK_THRESHOLD:
		if not is_through_pass:
			is_through_pass = true
			queue_redraw()


func end_gesture() -> void:
	if not is_pressed:
		return

	is_pressed = false
	just_released = true

	queue_redraw()


func consume_release() -> bool:
	if just_released:
		just_released = false
		return true

	return false


func reset_gesture() -> void:
	is_through_pass = false
	charge_time = 0.0

	queue_redraw()

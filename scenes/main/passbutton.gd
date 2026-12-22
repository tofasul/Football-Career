
extends Control

const BUTTON_SIZE := Vector2(150.0, 150.0)
const BUTTON_POSITION := Vector2(930.0, 500.0)

const MAX_CHARGE_TIME := 1.5
const FLICK_THRESHOLD := 35.0

var is_pressed := false
var charge_time := 0.0
var is_through_pass := false

var release_pending := false
var gesture_started := false

var start_position := Vector2.ZERO


func _ready() -> void:

	custom_minimum_size = BUTTON_SIZE
	size = BUTTON_SIZE
	position = BUTTON_POSITION

	mouse_filter = Control.MOUSE_FILTER_STOP

	queue_redraw()


func _process(delta: float) -> void:

	if is_pressed:

		charge_time = minf(
			charge_time + delta,
			MAX_CHARGE_TIME
		)

		queue_redraw()


func _gui_input(event: InputEvent) -> void:

	if event is InputEventMouseButton:

		if event.button_index == MOUSE_BUTTON_LEFT:

			if event.pressed:
				begin_gesture(event.position)
			else:
				end_gesture()

	elif event is InputEventMouseMotion:

		if is_pressed:
			update_gesture(event.position)

	elif event is InputEventScreenTouch:

		if event.pressed:
			begin_gesture(event.position)
		else:
			end_gesture()

	elif event is InputEventScreenDrag:

		if is_pressed:
			update_gesture(event.position)


# BEGIN

func begin_gesture(pointer_position: Vector2) -> void:

	if is_pressed:
		return

	is_pressed = true
	gesture_started = true

	start_position = pointer_position

	charge_time = 0.0
	is_through_pass = false
	release_pending = false

	queue_redraw()


# UPDATE

func update_gesture(pointer_position: Vector2) -> void:

	if not gesture_started:
		return

	var vertical_distance := (
		pointer_position.y - start_position.y
	)

	if vertical_distance >= FLICK_THRESHOLD:
		is_through_pass = true

	queue_redraw()


# RELEASE

func end_gesture() -> void:

	if not is_pressed:
		return

	is_pressed = false
	release_pending = true

	gesture_started = false

	queue_redraw()


# CONSUME RELEASE

func consume_release() -> bool:

	if not release_pending:
		return false

	release_pending = false
	return true


# RESET

func reset_gesture() -> void:

	is_pressed = false
	charge_time = 0.0
	is_through_pass = false
	release_pending = false
	gesture_started = false

	queue_redraw()


# APPEARANCE

func _draw() -> void:

	var center := BUTTON_SIZE / 2.0
	var radius := 65.0

	draw_circle(
		center + Vector2(2, 4),
		radius,
		Color(0, 0, 0, 0.3)
	)

	var button_color := Color("#2475E8")

	if is_pressed:
		button_color = Color("#1554A8")

	if is_through_pass:
		button_color = Color("#D97706")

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
		64,
		Color.WHITE,
		3.0
	)

	var label := "PASS"

	if is_through_pass:
		label = "THROUGH"

	var font := ThemeDB.fallback_font
	var font_size := 18

	var text_size := font.get_string_size(
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)

	draw_string(
		font,
		center - Vector2(text_size.x / 2.0, -6.0),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color.WHITE
	)

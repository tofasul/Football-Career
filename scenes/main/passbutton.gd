extends Control

const BUTTON_SIZE := Vector2(150.0, 150.0)
const BUTTON_POSITION := Vector2(930.0, 500.0)

const MAX_CHARGE_TIME := 1.5
const FLICK_THRESHOLD := 35.0

# Glass button look (visual only)
const BUTTON_RADIUS := 56.0
const RING_RADIUS := 68.0
const RING_WIDTH := 5.5
const RING_TRACK_EDGE := Color(1.0, 1.0, 1.0, 0.10)
const RING_TRACK := Color(0.04, 0.07, 0.13, 0.72)
const BUTTON_SHADOW := Color(0.0, 0.02, 0.06, 0.32)
const BUTTON_TEXT_IDLE := Color(0.95, 0.98, 1.0, 0.95)
const BUTTON_TEXT_ACTIVE := Color(1.0, 1.0, 1.0, 1.0)

# Normal pass (blue)
const NORMAL_RING := Color("#38BDF8")
const NORMAL_GLASS_IDLE := Color(0.07, 0.16, 0.34, 0.92)
const NORMAL_GLASS_IDLE_LIGHT := Color(0.17, 0.32, 0.54, 0.42)
const NORMAL_GLASS_ACTIVE := Color(0.10, 0.38, 0.80, 0.96)
const NORMAL_GLASS_ACTIVE_LIGHT := Color(0.35, 0.68, 1.0, 0.45)
const NORMAL_RIM_IDLE := Color(0.78, 0.90, 1.0, 0.55)
const NORMAL_RIM_ACTIVE := Color(0.62, 0.88, 1.0, 0.98)

# Through pass (amber, drag down)
const THROUGH_RING := Color("#FBBF24")
const THROUGH_GLASS_IDLE := Color(0.28, 0.17, 0.04, 0.92)
const THROUGH_GLASS_IDLE_LIGHT := Color(0.52, 0.34, 0.10, 0.42)
const THROUGH_GLASS_ACTIVE := Color(0.85, 0.47, 0.05, 0.96)
const THROUGH_GLASS_ACTIVE_LIGHT := Color(1.0, 0.76, 0.35, 0.45)
const THROUGH_RIM_IDLE := Color(1.0, 0.88, 0.62, 0.60)
const THROUGH_RIM_ACTIVE := Color(1.0, 0.82, 0.42, 0.98)

# Lofted pass (violet, drag up)
const LOFTED_RING := Color("#A78BFA")
const LOFTED_GLASS_IDLE := Color(0.18, 0.11, 0.34, 0.92)
const LOFTED_GLASS_IDLE_LIGHT := Color(0.34, 0.23, 0.56, 0.42)
const LOFTED_GLASS_ACTIVE := Color(0.46, 0.20, 0.86, 0.96)
const LOFTED_GLASS_ACTIVE_LIGHT := Color(0.72, 0.55, 1.0, 0.45)
const LOFTED_RIM_IDLE := Color(0.88, 0.80, 1.0, 0.60)
const LOFTED_RIM_ACTIVE := Color(0.80, 0.68, 1.0, 0.98)

var is_pressed := false
var charge_time := 0.0
var is_through_pass := false
var is_lofted_pass := false

var release_pending := false
var gesture_started := false

var start_position := Vector2.ZERO

# Visual-only state
var displayed_charge_ratio := 0.0
var pulse_time := 0.0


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

		pulse_time = fmod(pulse_time + delta, TAU)
		displayed_charge_ratio = clampf(
			charge_time / MAX_CHARGE_TIME,
			0.0,
			1.0
		)

		queue_redraw()

	elif displayed_charge_ratio > 0.0:

		# Snap the ring back to empty after the pass is released.
		displayed_charge_ratio = maxf(
			displayed_charge_ratio - delta * 6.0,
			0.0
		)

		if displayed_charge_ratio <= 0.002:
			displayed_charge_ratio = 0.0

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
	is_lofted_pass = false
	release_pending = false

	queue_redraw()


# UPDATE

func update_gesture(pointer_position: Vector2) -> void:

	if not gesture_started:
		return

	var vertical_distance := (
		pointer_position.y - start_position.y
	)

	# Drag DOWN = through pass. Drag UP = lofted pass.
	if vertical_distance >= FLICK_THRESHOLD:

		is_through_pass = true
		is_lofted_pass = false

	elif vertical_distance <= -FLICK_THRESHOLD:

		is_lofted_pass = true
		is_through_pass = false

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
	is_lofted_pass = false
	release_pending = false
	gesture_started = false
	displayed_charge_ratio = 0.0
	pulse_time = 0.0

	queue_redraw()


# APPEARANCE

func get_mode_ring_color() -> Color:

	if is_lofted_pass:
		return LOFTED_RING

	if is_through_pass:
		return THROUGH_RING

	return NORMAL_RING


func _draw() -> void:

	var center := size / 2.0

	draw_charge_ring(center)
	draw_button_body(center)
	draw_label_and_icon(center)


func draw_charge_ring(button_center: Vector2) -> void:

	# Dark grooved track with a faint bright edge.
	draw_arc(
		button_center,
		RING_RADIUS,
		0.0,
		TAU,
		80,
		RING_TRACK_EDGE,
		RING_WIDTH + 3.0,
		true
	)
	draw_arc(
		button_center,
		RING_RADIUS,
		0.0,
		TAU,
		80,
		RING_TRACK,
		RING_WIDTH + 0.5,
		true
	)

	var filled_ratio := clampf(displayed_charge_ratio, 0.0, 1.0)

	if filled_ratio <= 0.002:
		return

	var ring_color := get_mode_ring_color()
	var glow_alpha := 0.30

	# Subtle throb once the pass charge reaches full.
	if is_pressed and charge_time >= MAX_CHARGE_TIME - 0.001:
		glow_alpha = 0.34 + 0.24 * (
			0.5 + 0.5 * sin(pulse_time * 7.0)
		)

	var start_angle := -PI / 2.0
	var end_angle := start_angle + TAU * filled_ratio

	# Soft glow then the solid charge arc.
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		Color(ring_color.r, ring_color.g, ring_color.b, glow_alpha * 0.55),
		RING_WIDTH + 7.5,
		true
	)
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		Color(ring_color.r, ring_color.g, ring_color.b, glow_alpha),
		RING_WIDTH + 4.0,
		true
	)
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		ring_color,
		RING_WIDTH - 0.4,
		true
	)

	# Rounded bright tip at the end of the arc.
	var tip_center := button_center + Vector2(
		cos(end_angle),
		sin(end_angle)
	) * RING_RADIUS

	draw_circle(
		tip_center,
		RING_WIDTH * 0.58,
		ring_color.lightened(0.25)
	)


func draw_button_body(button_center: Vector2) -> void:

	var body_color := NORMAL_GLASS_IDLE
	var body_light := NORMAL_GLASS_IDLE_LIGHT
	var rim_color := NORMAL_RIM_IDLE
	var glow_color := NORMAL_RING

	if is_through_pass:
		body_color = THROUGH_GLASS_IDLE
		body_light = THROUGH_GLASS_IDLE_LIGHT
		rim_color = THROUGH_RIM_IDLE
		glow_color = THROUGH_RING

	elif is_lofted_pass:
		body_color = LOFTED_GLASS_IDLE
		body_light = LOFTED_GLASS_IDLE_LIGHT
		rim_color = LOFTED_RIM_IDLE
		glow_color = LOFTED_RING

	if is_pressed:

		if is_through_pass:
			body_color = THROUGH_GLASS_ACTIVE
			body_light = THROUGH_GLASS_ACTIVE_LIGHT
			rim_color = THROUGH_RIM_ACTIVE

		elif is_lofted_pass:
			body_color = LOFTED_GLASS_ACTIVE
			body_light = LOFTED_GLASS_ACTIVE_LIGHT
			rim_color = LOFTED_RIM_ACTIVE

		else:
			body_color = NORMAL_GLASS_ACTIVE
			body_light = NORMAL_GLASS_ACTIVE_LIGHT
			rim_color = NORMAL_RIM_ACTIVE

	# Soft coloured outer glow while the button is held.
	if is_pressed:

		var glow_strength := 0.22 + 0.08 * (
			0.5 + 0.5 * sin(pulse_time * 6.0)
		)

		draw_circle(
			button_center,
			BUTTON_RADIUS + 10.5,
			Color(
				glow_color.r,
				glow_color.g,
				glow_color.b,
				glow_strength * 0.50
			)
		)
		draw_circle(
			button_center,
			BUTTON_RADIUS + 4.0,
			Color(
				glow_color.r,
				glow_color.g,
				glow_color.b,
				glow_strength
			)
		)

	# Drop shadow under the glass button.
	draw_circle(
		button_center + Vector2(0.0, 4.5),
		BUTTON_RADIUS + 1.0,
		BUTTON_SHADOW
	)

	# Layered dark glass fill.
	draw_circle(button_center, BUTTON_RADIUS, body_color)
	draw_circle(button_center, BUTTON_RADIUS - 6.0, body_light)

	# Outer rim and thin inner rim.
	draw_arc(
		button_center,
		BUTTON_RADIUS,
		0.0,
		TAU,
		64,
		rim_color,
		2.6,
		true
	)
	draw_arc(
		button_center,
		BUTTON_RADIUS - 6.5,
		0.0,
		TAU,
		64,
		Color(1.0, 1.0, 1.0, 0.12),
		1.4,
		true
	)

	# Glossy top-left sheen and darker bottom-right shade.
	draw_arc(
		button_center,
		BUTTON_RADIUS - 4.0,
		PI * 0.94,
		PI * 1.78,
		28,
		Color(1.0, 1.0, 1.0, 0.24),
		2.4,
		true
	)
	draw_arc(
		button_center,
		BUTTON_RADIUS - 4.0,
		PI * 0.10,
		PI * 0.80,
		28,
		Color(0.0, 0.0, 0.0, 0.22),
		3.2,
		true
	)

	# Glassy highlight spot in the upper-left.
	draw_circle(
		button_center + Vector2(-19.0, -20.0),
		10.5,
		Color(1.0, 1.0, 1.0, 0.07)
	)
	draw_circle(
		button_center + Vector2(-23.0, -24.0),
		4.0,
		Color(1.0, 1.0, 1.0, 0.16)
	)


func draw_label_and_icon(button_center: Vector2) -> void:

	var label_color := BUTTON_TEXT_IDLE

	if is_pressed:
		label_color = BUTTON_TEXT_ACTIVE

	var icon_color := label_color
	icon_color.a = label_color.a * 0.92
	var icon_center := button_center + Vector2(0.0, -19.0)

	# Gesture hint chevrons: up = lofted pass, down = through pass.
	draw_gesture_hints(button_center)

	# Mode icon above the label.
	if is_through_pass:

		draw_down_arrow(icon_center, icon_color)

	elif is_lofted_pass:

		draw_lofted_arrow(icon_center, icon_color)

	else:

		draw_forward_chevrons(icon_center, icon_color)

	var label := "PASS"

	if is_through_pass:
		label = "THROUGH"

	elif is_lofted_pass:
		label = "LOFTED"

	var font := ThemeDB.fallback_font
	var font_size := 16
	var text_size := font.get_string_size(
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)
	var text_position := Vector2(
		button_center.x - text_size.x / 2.0,
		button_center.y + 13.0
	)

	draw_string(
		font,
		text_position + Vector2(0.0, 1.5),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color(0.0, 0.0, 0.0, 0.40)
	)
	draw_string(
		font,
		text_position,
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		label_color
	)


func draw_gesture_hints(button_center: Vector2) -> void:

	var up_color := Color(1.0, 1.0, 1.0, 0.30)
	var down_color := Color(1.0, 1.0, 1.0, 0.30)

	if is_lofted_pass:
		up_color = LOFTED_RING.lightened(0.25)

	if is_through_pass:
		down_color = THROUGH_RING.lightened(0.15)

	# Up chevron near the top of the button (lofted hint).
	var up_y := button_center.y - 43.0
	draw_polyline(
		PackedVector2Array([
			Vector2(button_center.x - 5.0, up_y + 3.5),
			Vector2(button_center.x, up_y - 3.0),
			Vector2(button_center.x + 5.0, up_y + 3.5)
		]),
		up_color,
		2.4,
		true
	)

	# Down chevron near the bottom of the button (through hint).
	var down_y := button_center.y + 45.0
	draw_polyline(
		PackedVector2Array([
			Vector2(button_center.x - 5.0, down_y - 3.5),
			Vector2(button_center.x, down_y + 3.0),
			Vector2(button_center.x + 5.0, down_y - 3.5)
		]),
		down_color,
		2.4,
		true
	)


func draw_forward_chevrons(icon_center: Vector2, icon_color: Color) -> void:

	# Double chevron pointing right = normal quick pass.
	for chevron_shift in [-8.0, 3.0]:
		draw_polyline(
			PackedVector2Array([
				icon_center + Vector2(chevron_shift - 2.0, -6.0),
				icon_center + Vector2(chevron_shift + 4.0, 0.0),
				icon_center + Vector2(chevron_shift - 2.0, 6.0)
			]),
			icon_color,
			2.8,
			true
		)


func draw_down_arrow(icon_center: Vector2, icon_color: Color) -> void:

	# Shaft and arrowhead pointing down = through pass.
	draw_line(
		icon_center + Vector2(0.0, -7.0),
		icon_center + Vector2(0.0, 5.5),
		icon_color,
		2.8,
		true
	)
	draw_polyline(
		PackedVector2Array([
			icon_center + Vector2(-5.5, 1.0),
			icon_center + Vector2(0.0, 6.5),
			icon_center + Vector2(5.5, 1.0)
		]),
		icon_color,
		2.8,
		true
	)


func draw_lofted_arrow(icon_center: Vector2, icon_color: Color) -> void:

	# Upward arrow over a small curved arc = lofted pass.
	draw_line(
		icon_center + Vector2(0.0, -6.0),
		icon_center + Vector2(0.0, 4.0),
		icon_color,
		2.8,
		true
	)
	draw_polyline(
		PackedVector2Array([
			icon_center + Vector2(-5.5, -1.0),
			icon_center + Vector2(0.0, -6.5),
			icon_center + Vector2(5.5, -1.0)
		]),
		icon_color,
		2.8,
		true
	)
	draw_arc(
		icon_center + Vector2(0.0, 2.0),
		10.0,
		PI * 0.16,
		PI * 0.84,
		14,
		icon_color,
		2.2,
		true
	)

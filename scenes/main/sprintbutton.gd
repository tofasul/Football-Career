extends Control

const BUTTON_RADIUS := 58.0
const RING_RADIUS := 70.0
const RING_WIDTH := 6.0

# Glass button look (visual only)
const RING_TRACK_EDGE := Color(1.0, 1.0, 1.0, 0.10)
const RING_TRACK := Color(0.04, 0.07, 0.13, 0.72)
const STAMINA_GREEN := Color("#22C55E")
const STAMINA_AMBER := Color("#F59E0B")
const STAMINA_RED := Color("#EF4444")
const BUTTON_GLASS_IDLE := Color(0.08, 0.16, 0.30, 0.92)
const BUTTON_GLASS_IDLE_LIGHT := Color(0.17, 0.30, 0.48, 0.42)
const BUTTON_GLASS_ACTIVE := Color(0.10, 0.36, 0.72, 0.96)
const BUTTON_GLASS_ACTIVE_LIGHT := Color(0.35, 0.66, 0.98, 0.45)
const BUTTON_GLASS_EXHAUSTED := Color(0.27, 0.11, 0.14, 0.94)
const BUTTON_GLASS_EXHAUSTED_LIGHT := Color(0.50, 0.20, 0.24, 0.42)
const BUTTON_RIM_IDLE := Color(0.78, 0.90, 1.0, 0.55)
const BUTTON_RIM_ACTIVE := Color(0.62, 0.88, 1.0, 0.96)
const BUTTON_SHADOW := Color(0.0, 0.02, 0.06, 0.32)
const BUTTON_GLOW_ACTIVE := Color(0.25, 0.68, 1.0, 1.0)
const BUTTON_GLOW_EXHAUSTED := Color(0.95, 0.30, 0.30, 1.0)
const BUTTON_TEXT_IDLE := Color(0.95, 0.98, 1.0, 0.95)
const BUTTON_TEXT_ACTIVE := Color(1.0, 1.0, 1.0, 1.0)
const BUTTON_TEXT_EXHAUSTED := Color(1.0, 0.84, 0.84, 0.88)

var is_pressed := false

# Visual-only stamina ring state (read from No. 8, never changes gameplay)
var player_ref: Node = null
var stamina_ratio := 1.0
var displayed_stamina_ratio := 1.0
var exhausted := false
var pulse_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if not is_instance_valid(player_ref):
		player_ref = find_player()

	if not is_instance_valid(player_ref):
		return

	var target_ratio := stamina_ratio
	var raw_max = player_ref.get("max_stamina")
	var raw_stamina = player_ref.get("stamina")

	if raw_max != null and raw_stamina != null:
		target_ratio = clampf(
			float(raw_stamina) / maxf(float(raw_max), 1.0),
			0.0,
			1.0
		)

	var target_exhausted := false
	var raw_exhausted = player_ref.get("is_exhausted")

	if raw_exhausted != null:
		target_exhausted = bool(raw_exhausted)

	stamina_ratio = target_ratio
	exhausted = target_exhausted

	# Ease the ring toward the real stamina value instead of jumping.
	var previous_display := displayed_stamina_ratio
	displayed_stamina_ratio = lerpf(
		displayed_stamina_ratio,
		stamina_ratio,
		clampf(delta * 12.0, 0.0, 1.0)
	)

	if absf(displayed_stamina_ratio - stamina_ratio) < 0.002:
		displayed_stamina_ratio = stamina_ratio

	var needs_redraw := not is_equal_approx(
		previous_display,
		displayed_stamina_ratio
	)

	if exhausted:
		pulse_time = fmod(pulse_time + delta, TAU)
		needs_redraw = true
	elif pulse_time != 0.0:
		pulse_time = 0.0
		needs_redraw = true

	if needs_redraw:
		queue_redraw()


func find_player() -> Node:
	var player_node := get_node_or_null("../../player")

	if player_node != null:
		return player_node

	var scene_root := get_tree().current_scene

	if scene_root == null:
		return null

	return scene_root.get_node_or_null("player")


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


func get_stamina_ring_color(ratio: float) -> Color:

	if ratio <= 0.5:
		return STAMINA_RED.lerp(
			STAMINA_AMBER,
			clampf(ratio / 0.5, 0.0, 1.0)
		)

	return STAMINA_AMBER.lerp(
		STAMINA_GREEN,
		clampf((ratio - 0.5) / 0.5, 0.0, 1.0)
	)


func _draw() -> void:
	var center := size / 2.0

	draw_ring(center)
	draw_button_body(center)
	draw_label_and_icon(center)


func draw_ring(button_center: Vector2) -> void:
	var filled_ratio := clampf(displayed_stamina_ratio, 0.0, 1.0)
	var ring_color := get_stamina_ring_color(filled_ratio)
	var glow_alpha := 0.30

	if exhausted:
		ring_color = STAMINA_RED
		glow_alpha = 0.16 + 0.26 * (
			0.5 + 0.5 * sin(pulse_time * 3.4)
		)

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

	if filled_ratio <= 0.002:
		return

	var start_angle := -PI / 2.0
	var end_angle := start_angle + TAU * filled_ratio

	# Soft glow then the solid stamina arc.
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		Color(ring_color.r, ring_color.g, ring_color.b, glow_alpha * 0.55),
		RING_WIDTH + 8.0,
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
		RING_WIDTH * 0.55,
		ring_color.lightened(0.22)
	)


func draw_button_body(button_center: Vector2) -> void:
	var body_color := BUTTON_GLASS_IDLE
	var body_light := BUTTON_GLASS_IDLE_LIGHT
	var rim_color := BUTTON_RIM_IDLE

	if is_pressed:
		body_color = BUTTON_GLASS_ACTIVE
		body_light = BUTTON_GLASS_ACTIVE_LIGHT
		rim_color = BUTTON_RIM_ACTIVE

	if exhausted:
		body_color = BUTTON_GLASS_EXHAUSTED
		body_light = BUTTON_GLASS_EXHAUSTED_LIGHT
		rim_color = Color(0.96, 0.48, 0.48, 0.86)

	# Soft outer glow while held or while exhausted.
	if is_pressed or exhausted:
		var glow_color := BUTTON_GLOW_ACTIVE
		var glow_alpha := 0.22

		if exhausted:
			glow_color = BUTTON_GLOW_EXHAUSTED
			glow_alpha = 0.10 + 0.16 * (
				0.5 + 0.5 * sin(pulse_time * 3.4)
			)

		draw_circle(
			button_center,
			BUTTON_RADIUS + 11.0,
			Color(glow_color.r, glow_color.g, glow_color.b, glow_alpha * 0.50)
		)
		draw_circle(
			button_center,
			BUTTON_RADIUS + 4.5,
			Color(glow_color.r, glow_color.g, glow_color.b, glow_alpha)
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
		button_center + Vector2(-20.0, -21.0),
		11.0,
		Color(1.0, 1.0, 1.0, 0.07)
	)
	draw_circle(
		button_center + Vector2(-24.0, -25.0),
		4.2,
		Color(1.0, 1.0, 1.0, 0.16)
	)


func draw_label_and_icon(button_center: Vector2) -> void:
	var label_color := BUTTON_TEXT_IDLE

	if is_pressed:
		label_color = BUTTON_TEXT_ACTIVE

	if exhausted:
		label_color = BUTTON_TEXT_EXHAUSTED

	# Double chevron sprint icon above the label.
	var icon_color := label_color
	icon_color.a = label_color.a * 0.92
	var icon_y := button_center.y - 17.0

	draw_chevron(button_center.x - 8.0, icon_y, icon_color)
	draw_chevron(button_center.x + 7.0, icon_y, icon_color)

	# Centered "SPRINT" label with a small drop shadow.
	var font := ThemeDB.fallback_font
	var label_text := "SPRINT"
	var font_size := 18
	var text_size := font.get_string_size(
		label_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)
	var text_position := Vector2(
		button_center.x - text_size.x / 2.0,
		button_center.y + 15.0
	)

	draw_string(
		font,
		text_position + Vector2(0.0, 1.5),
		label_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color(0.0, 0.0, 0.0, 0.40)
	)
	draw_string(
		font,
		text_position,
		label_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		label_color
	)


func draw_chevron(
	chevron_x: float,
	chevron_y: float,
	chevron_color: Color
) -> void:
	var points := PackedVector2Array([
		Vector2(chevron_x - 4.0, chevron_y - 6.5),
		Vector2(chevron_x + 2.5, chevron_y),
		Vector2(chevron_x - 4.0, chevron_y + 6.5)
	])

	draw_polyline(points, chevron_color, 3.0, true)

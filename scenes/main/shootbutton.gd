extends Control

const BUTTON_RADIUS := 57.0
const RING_RADIUS := 68.0
const RING_WIDTH := 5.5

# Keep in sync with MAX_CHARGE_TIME in scenes/players/player.gd (read-only use).
const SHOT_MAX_CHARGE_TIME := 2.0

# Glass button look (visual only)
const RING_TRACK_EDGE := Color(1.0, 1.0, 1.0, 0.10)
const RING_TRACK := Color(0.09, 0.05, 0.07, 0.72)
const CHARGE_GREEN := Color("#22C55E")
const CHARGE_YELLOW := Color("#FACC15")
const CHARGE_RED := Color("#EF4444")
const BUTTON_GLASS_IDLE := Color(0.30, 0.08, 0.10, 0.92)
const BUTTON_GLASS_IDLE_LIGHT := Color(0.50, 0.17, 0.19, 0.42)
const BUTTON_GLASS_ACTIVE := Color(0.78, 0.15, 0.17, 0.96)
const BUTTON_GLASS_ACTIVE_LIGHT := Color(1.0, 0.42, 0.42, 0.45)
const BUTTON_RIM_IDLE := Color(1.0, 0.82, 0.82, 0.55)
const BUTTON_RIM_ACTIVE := Color(1.0, 0.74, 0.74, 0.98)
const BUTTON_SHADOW := Color(0.06, 0.0, 0.0, 0.34)
const BUTTON_GLOW := Color(1.0, 0.32, 0.32, 1.0)
const BUTTON_TEXT_IDLE := Color(0.98, 0.94, 0.94, 0.95)
const BUTTON_TEXT_ACTIVE := Color(1.0, 1.0, 1.0, 1.0)

var is_pressed: bool = false

# Visual-only shot charge state (read from No. 8, never changes gameplay)
var player_ref: Node = null
var charge_ratio := 0.0
var displayed_charge_ratio := 0.0
var charging := false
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

	var raw_charging = player_ref.get("is_charging_shot")
	var raw_charge = player_ref.get("shot_charge")
	var target_ratio := 0.0
	var target_charging := false

	if raw_charging != null and raw_charge != null:
		target_charging = bool(raw_charging)

		if target_charging:
			target_ratio = clampf(
				float(raw_charge) / SHOT_MAX_CHARGE_TIME,
				0.0,
				1.0
			)

	charging = target_charging
	charge_ratio = target_ratio

	# Ease the ring fill so it grows smoothly then snaps back to empty.
	var previous_display := displayed_charge_ratio
	displayed_charge_ratio = lerpf(
		displayed_charge_ratio,
		charge_ratio,
		clampf(delta * 18.0, 0.0, 1.0)
	)

	if absf(displayed_charge_ratio - charge_ratio) < 0.002:
		displayed_charge_ratio = charge_ratio

	if displayed_charge_ratio < 0.0005 and charge_ratio <= 0.0:
		displayed_charge_ratio = 0.0

	var needs_redraw := not is_equal_approx(
		previous_display,
		displayed_charge_ratio
	)

	if charging:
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


func get_charge_ring_color(ratio: float) -> Color:

	if ratio <= 0.4:
		return CHARGE_GREEN.lerp(
			CHARGE_YELLOW,
			clampf(ratio / 0.4, 0.0, 1.0)
		)

	if ratio <= 0.7:
		return CHARGE_YELLOW.lerp(
			CHARGE_RED,
			clampf((ratio - 0.4) / 0.3, 0.0, 1.0)
		)

	return CHARGE_RED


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

	var ring_color := get_charge_ring_color(filled_ratio)
	var glow_alpha := 0.30

	# Subtle throb when the shot is fully charged.
	if charging and charge_ratio >= 0.999:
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
	var body_color := BUTTON_GLASS_IDLE
	var body_light := BUTTON_GLASS_IDLE_LIGHT
	var rim_color := BUTTON_RIM_IDLE

	if is_pressed or charging:
		body_color = BUTTON_GLASS_ACTIVE
		body_light = BUTTON_GLASS_ACTIVE_LIGHT
		rim_color = BUTTON_RIM_ACTIVE

	# Soft red outer glow while held or while charging a shot.
	if is_pressed or charging:
		var glow_strength := 0.24

		if charging:
			glow_strength = 0.20 + 0.12 * (
				0.5 + 0.5 * sin(pulse_time * 6.0)
			)

		draw_circle(
			button_center,
			BUTTON_RADIUS + 10.5,
			Color(
				BUTTON_GLOW.r,
				BUTTON_GLOW.g,
				BUTTON_GLOW.b,
				glow_strength * 0.50
			)
		)
		draw_circle(
			button_center,
			BUTTON_RADIUS + 4.0,
			Color(
				BUTTON_GLOW.r,
				BUTTON_GLOW.g,
				BUTTON_GLOW.b,
				glow_strength
			)
		)

	# Drop shadow under the glass button.
	draw_circle(
		button_center + Vector2(0.0, 4.5),
		BUTTON_RADIUS + 1.0,
		BUTTON_SHADOW
	)

	# Layered dark red glass fill.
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

	if is_pressed or charging:
		label_color = BUTTON_TEXT_ACTIVE

	# Small target / crosshair icon above the label.
	var icon_color := label_color
	icon_color.a = label_color.a * 0.92
	var icon_center := button_center + Vector2(0.0, -17.0)

	draw_arc(
		icon_center,
		7.5,
		0.0,
		TAU,
		28,
		icon_color,
		2.2,
		true
	)
	draw_circle(icon_center, 2.2, icon_color)
	draw_line(
		icon_center + Vector2(-11.5, 0.0),
		icon_center + Vector2(-5.5, 0.0),
		icon_color,
		2.2,
		true
	)
	draw_line(
		icon_center + Vector2(5.5, 0.0),
		icon_center + Vector2(11.5, 0.0),
		icon_color,
		2.2,
		true
	)
	draw_line(
		icon_center + Vector2(0.0, -11.5),
		icon_center + Vector2(0.0, -5.5),
		icon_color,
		2.2,
		true
	)
	draw_line(
		icon_center + Vector2(0.0, 5.5),
		icon_center + Vector2(0.0, 11.5),
		icon_color,
		2.2,
		true
	)

	# Centered "SHOOT" label with a small drop shadow.
	var font := ThemeDB.fallback_font
	var label_text := "SHOOT"
	var font_size := 17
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

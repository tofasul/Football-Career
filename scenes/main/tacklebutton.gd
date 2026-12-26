extends Control

const BUTTON_RADIUS := 56.0
const RING_RADIUS := 68.0
const RING_WIDTH := 5.5

# Keep in sync with TACKLE_COOLDOWN in scenes/players/player.gd (read-only use).
const TACKLE_COOLDOWN_FULL := 0.75

# Glass button look (visual only)
const RING_TRACK_EDGE := Color(1.0, 1.0, 1.0, 0.10)
const RING_TRACK := Color(0.08, 0.05, 0.06, 0.72)
const COOLDOWN_RING := Color("#F97316")
const BUTTON_GLASS_IDLE := Color(0.30, 0.08, 0.10, 0.92)
const BUTTON_GLASS_IDLE_LIGHT := Color(0.50, 0.17, 0.19, 0.42)
const BUTTON_GLASS_ACTIVE := Color(0.80, 0.16, 0.18, 0.96)
const BUTTON_GLASS_ACTIVE_LIGHT := Color(1.0, 0.44, 0.44, 0.45)
const BUTTON_GLASS_COOLDOWN := Color(0.13, 0.08, 0.09, 0.88)
const BUTTON_GLASS_COOLDOWN_LIGHT := Color(0.22, 0.13, 0.14, 0.30)
const BUTTON_RIM_IDLE := Color(1.0, 0.82, 0.82, 0.55)
const BUTTON_RIM_ACTIVE := Color(1.0, 0.74, 0.74, 0.98)
const BUTTON_RIM_COOLDOWN := Color(0.85, 0.70, 0.70, 0.30)
const BUTTON_SHADOW := Color(0.06, 0.0, 0.0, 0.34)
const BUTTON_GLOW := Color(1.0, 0.32, 0.32, 1.0)
const BUTTON_TEXT_IDLE := Color(0.98, 0.94, 0.94, 0.95)
const BUTTON_TEXT_ACTIVE := Color(1.0, 1.0, 1.0, 1.0)
const BUTTON_TEXT_COOLDOWN := Color(0.95, 0.88, 0.88, 0.50)

var tackle_requested := false
var is_pressed := false

# Visual-only cooldown state (read from No. 8, never changes gameplay)
var player_ref: Node = null
var cooldown_ratio := 0.0
var displayed_cooldown_ratio := 0.0
var cooling := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 10
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if not is_instance_valid(player_ref):
		player_ref = find_player()

	if not is_instance_valid(player_ref):
		return

	var raw_cooldown = player_ref.get("tackle_cooldown")
	var target_ratio := 0.0

	if raw_cooldown != null:
		target_ratio = clampf(
			float(raw_cooldown) / TACKLE_COOLDOWN_FULL,
			0.0,
			1.0
		)

	var previous_display := displayed_cooldown_ratio
	var previous_cooling := cooling

	cooldown_ratio = target_ratio
	cooling = cooldown_ratio > 0.0005

	# Ease the ring as it drains back to empty while recovering.
	displayed_cooldown_ratio = lerpf(
		displayed_cooldown_ratio,
		cooldown_ratio,
		clampf(delta * 20.0, 0.0, 1.0)
	)

	if absf(displayed_cooldown_ratio - cooldown_ratio) < 0.002:
		displayed_cooldown_ratio = cooldown_ratio

	if displayed_cooldown_ratio < 0.002 and cooldown_ratio <= 0.0:
		displayed_cooldown_ratio = 0.0

	if (
		cooling
		or previous_cooling
		or not is_equal_approx(previous_display, displayed_cooldown_ratio)
	):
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

	draw_cooldown_ring(center)
	draw_button_body(center)
	draw_label_and_icon(center)


func draw_cooldown_ring(button_center: Vector2) -> void:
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

	var filled_ratio := clampf(displayed_cooldown_ratio, 0.0, 1.0)

	if filled_ratio <= 0.002:
		return

	var start_angle := -PI / 2.0
	var end_angle := start_angle + TAU * filled_ratio
	var glow_alpha := 0.30

	# Soft glow then the solid cooldown arc.
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		Color(
			COOLDOWN_RING.r,
			COOLDOWN_RING.g,
			COOLDOWN_RING.b,
			glow_alpha * 0.55
		),
		RING_WIDTH + 7.5,
		true
	)
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		Color(
			COOLDOWN_RING.r,
			COOLDOWN_RING.g,
			COOLDOWN_RING.b,
			glow_alpha
		),
		RING_WIDTH + 4.0,
		true
	)
	draw_arc(
		button_center,
		RING_RADIUS,
		start_angle,
		end_angle,
		80,
		COOLDOWN_RING,
		RING_WIDTH - 0.4,
		true
	)

	# Rounded bright tip at the draining end of the arc.
	var tip_center := button_center + Vector2(
		cos(end_angle),
		sin(end_angle)
	) * RING_RADIUS

	draw_circle(
		tip_center,
		RING_WIDTH * 0.58,
		COOLDOWN_RING.lightened(0.25)
	)


func draw_button_body(button_center: Vector2) -> void:
	var body_color := BUTTON_GLASS_IDLE
	var body_light := BUTTON_GLASS_IDLE_LIGHT
	var rim_color := BUTTON_RIM_IDLE
	var active_look := is_pressed and not cooling

	if active_look:
		body_color = BUTTON_GLASS_ACTIVE
		body_light = BUTTON_GLASS_ACTIVE_LIGHT
		rim_color = BUTTON_RIM_ACTIVE

	elif cooling:
		body_color = BUTTON_GLASS_COOLDOWN
		body_light = BUTTON_GLASS_COOLDOWN_LIGHT
		rim_color = BUTTON_RIM_COOLDOWN

	# Soft red outer glow only while the button is pressed and ready.
	if active_look:
		draw_circle(
			button_center,
			BUTTON_RADIUS + 10.5,
			Color(
				BUTTON_GLOW.r,
				BUTTON_GLOW.g,
				BUTTON_GLOW.b,
				0.24 * 0.50
			)
		)
		draw_circle(
			button_center,
			BUTTON_RADIUS + 4.0,
			Color(
				BUTTON_GLOW.r,
				BUTTON_GLOW.g,
				BUTTON_GLOW.b,
				0.24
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
	var sheen_alpha := 0.24

	if cooling and not active_look:
		sheen_alpha = 0.10

	draw_arc(
		button_center,
		BUTTON_RADIUS - 4.0,
		PI * 0.94,
		PI * 1.78,
		28,
		Color(1.0, 1.0, 1.0, sheen_alpha),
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
		Color(1.0, 1.0, 1.0, 0.07 * (sheen_alpha / 0.24))
	)
	draw_circle(
		button_center + Vector2(-23.0, -24.0),
		4.0,
		Color(1.0, 1.0, 1.0, 0.16 * (sheen_alpha / 0.24))
	)


func draw_label_and_icon(button_center: Vector2) -> void:
	var label_color := BUTTON_TEXT_IDLE
	var active_look := is_pressed and not cooling

	if active_look:
		label_color = BUTTON_TEXT_ACTIVE
	elif cooling:
		label_color = BUTTON_TEXT_COOLDOWN

	# Small circled cross icon above the label.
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
	draw_line(
		icon_center + Vector2(-3.6, -3.6),
		icon_center + Vector2(3.6, 3.6),
		icon_color,
		2.2,
		true
	)
	draw_line(
		icon_center + Vector2(3.6, -3.6),
		icon_center + Vector2(-3.6, 3.6),
		icon_color,
		2.2,
		true
	)

	# Centered "TACKLE" label with a small drop shadow.
	var font := ThemeDB.fallback_font
	var label_text := "TACKLE"
	var font_size := 15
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

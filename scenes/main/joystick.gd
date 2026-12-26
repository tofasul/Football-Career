extends Control

const MAX_DISTANCE := 65.0
const OUTER_RADIUS := 110.0
const KNOB_RADIUS := 34.0

# Glass joystick look (visual only)
const JOYSTICK_GLASS := Color(0.07, 0.11, 0.18, 0.80)
const JOYSTICK_GLASS_MID := Color(0.12, 0.18, 0.27, 0.55)
const JOYSTICK_GLASS_LIGHT := Color(0.18, 0.26, 0.36, 0.28)
const JOYSTICK_RIM := Color(0.78, 0.90, 1.0, 0.52)
const JOYSTICK_RIM_SOFT := Color(1.0, 1.0, 1.0, 0.16)
const JOYSTICK_GLOW := Color(0.25, 0.74, 1.0, 0.20)
const JOYSTICK_GLOW_SOFT := Color(0.25, 0.74, 1.0, 0.10)
const JOYSTICK_ACCENT := Color(0.30, 0.78, 1.0, 0.95)
const JOYSTICK_SECONDARY_RING := Color(1.0, 1.0, 1.0, 0.14)
const JOYSTICK_HINT := Color(0.86, 0.93, 1.0, 0.38)
const JOYSTICK_HINT_ACTIVE := Color(0.42, 0.85, 1.0, 0.95)
const JOYSTICK_STEM := Color(0.42, 0.84, 1.0, 0.38)
const KNOB_SHADOW := Color(0.0, 0.02, 0.06, 0.30)
const KNOB_GLOW := Color(0.32, 0.80, 1.0, 0.16)
const KNOB_GLASS := Color(0.90, 0.96, 1.0, 0.96)
const KNOB_SHADE := Color(0.58, 0.75, 0.92, 0.50)
const KNOB_RIM_IDLE := Color(0.88, 0.95, 1.0, 0.78)
const KNOB_RIM_ACTIVE := Color(0.26, 0.76, 1.0, 0.98)
const KNOB_HIGHLIGHT := Color(1.0, 1.0, 1.0, 0.96)
const KNOB_INNER_RING := Color(0.16, 0.50, 0.78, 0.34)
const HINT_ANGLES: Array[float] = [
	-PI / 2.0,
	0.0,
	PI / 2.0,
	PI
]

var direction := Vector2.ZERO
var is_dragging := false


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
	var drag_offset := input_position - center

	drag_offset = drag_offset.limit_length(MAX_DISTANCE)

	direction = drag_offset / MAX_DISTANCE
	queue_redraw()


func reset_joystick() -> void:
	direction = Vector2.ZERO
	is_dragging = false
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var active := is_dragging or direction.length_squared() > 0.0001

	draw_base(center, active)
	draw_direction_hints(center)
	draw_active_guides(center, active)
	draw_knob(center, active)


func draw_base(
	joystick_center: Vector2,
	active: bool
) -> void:
	# Soft cyan glow around the joystick while it is being used.
	if active:
		draw_circle(joystick_center, OUTER_RADIUS + 8.0, JOYSTICK_GLOW_SOFT)
		draw_circle(joystick_center, OUTER_RADIUS + 3.0, JOYSTICK_GLOW)

	# Drop shadow under the glass base.
	draw_circle(
		joystick_center + Vector2(0.0, 5.0),
		OUTER_RADIUS + 1.5,
		Color(0.0, 0.0, 0.0, 0.28)
	)

	# Dark glass base with a soft brighter center.
	draw_circle(joystick_center, OUTER_RADIUS, JOYSTICK_GLASS)
	draw_circle(joystick_center, OUTER_RADIUS - 6.0, JOYSTICK_GLASS_MID)
	draw_circle(joystick_center, OUTER_RADIUS - 22.0, JOYSTICK_GLASS_LIGHT)

	# Outer glass rim.
	var rim_color := JOYSTICK_RIM

	if active:
		rim_color = JOYSTICK_ACCENT

	draw_arc(
		joystick_center,
		OUTER_RADIUS,
		0.0,
		TAU,
		72,
		rim_color,
		2.6,
		true
	)

	# Thin inner rim.
	draw_arc(
		joystick_center,
		OUTER_RADIUS - 7.0,
		0.0,
		TAU,
		64,
		JOYSTICK_RIM_SOFT,
		1.4,
		true
	)

	# Glossy top-left sheen and darker bottom-right shade.
	draw_arc(
		joystick_center,
		OUTER_RADIUS - 4.0,
		PI * 0.94,
		PI * 1.78,
		32,
		Color(1.0, 1.0, 1.0, 0.24),
		2.4,
		true
	)
	draw_arc(
		joystick_center,
		OUTER_RADIUS - 4.0,
		PI * 0.10,
		PI * 0.78,
		32,
		Color(0.0, 0.0, 0.0, 0.24),
		3.0,
		true
	)

	# Faint guide ring at the maximum stick travel.
	draw_arc(
		joystick_center,
		MAX_DISTANCE,
		0.0,
		TAU,
		64,
		JOYSTICK_SECONDARY_RING,
		1.6,
		true
	)


func draw_direction_hints(joystick_center: Vector2) -> void:
	var aim_direction := Vector2.ZERO

	if direction.length_squared() > 0.0025:
		aim_direction = direction.normalized()

	for hint_angle in HINT_ANGLES:

		var hint_direction := Vector2(
			cos(hint_angle),
			sin(hint_angle)
		)
		var alignment := 0.0

		if aim_direction != Vector2.ZERO:
			alignment = maxf(aim_direction.dot(hint_direction), 0.0)

		var hint_color := JOYSTICK_HINT.lerp(
			JOYSTICK_HINT_ACTIVE,
			clampf(alignment * 1.15, 0.0, 1.0)
		)

		# Small chevron pointing outward from the stick rim.
		var tip := joystick_center + hint_direction * 96.0
		var base_center := joystick_center + hint_direction * 87.0
		var side := Vector2(-hint_direction.y, hint_direction.x) * 5.0

		draw_colored_polygon(
			PackedVector2Array([
				tip,
				base_center + side,
				base_center - side
			]),
			hint_color
		)


func draw_active_guides(
	joystick_center: Vector2,
	active: bool
) -> void:
	if not active or direction.length_squared() < 0.0025:
		return

	var aim_direction := direction.normalized()
	var aim_angle := aim_direction.angle()
	var knob_center := joystick_center + direction * MAX_DISTANCE

	# Glowing arc on the travel ring showing the aim direction.
	draw_arc(
		joystick_center,
		MAX_DISTANCE,
		aim_angle - 0.42,
		aim_angle + 0.42,
		14,
		JOYSTICK_GLOW,
		9.0,
		true
	)
	draw_arc(
		joystick_center,
		MAX_DISTANCE,
		aim_angle - 0.42,
		aim_angle + 0.42,
		14,
		JOYSTICK_ACCENT,
		4.0,
		true
	)

	# Soft stem line from the center to the knob.
	draw_line(
		joystick_center,
		knob_center,
		JOYSTICK_STEM,
		3.0,
		true
	)


func draw_knob(
	joystick_center: Vector2,
	active: bool
) -> void:
	var knob_center := joystick_center + direction * MAX_DISTANCE

	# Soft glow around the knob while steering.
	if active:
		draw_circle(knob_center, KNOB_RADIUS + 11.0, KNOB_GLOW)

	# Shadow under the knob.
	draw_circle(
		knob_center + Vector2(0.0, 5.0),
		KNOB_RADIUS + 1.0,
		KNOB_SHADOW
	)

	# Accent rim.
	var rim_color := KNOB_RIM_IDLE

	if active:
		rim_color = KNOB_RIM_ACTIVE

	draw_circle(knob_center, KNOB_RADIUS + 2.6, rim_color)

	# Glass body with a cooler lower shade.
	draw_circle(knob_center, KNOB_RADIUS, KNOB_GLASS)
	draw_circle(
		knob_center + Vector2(0.0, 4.0),
		KNOB_RADIUS - 5.5,
		KNOB_SHADE
	)

	# Bright top gloss and curved highlight.
	draw_circle(
		knob_center + Vector2(-2.5, -4.5),
		KNOB_RADIUS - 12.0,
		Color(1.0, 1.0, 1.0, 0.62)
	)
	draw_arc(
		knob_center,
		KNOB_RADIUS - 8.5,
		PI * 1.05,
		PI * 1.62,
		18,
		Color(1.0, 1.0, 1.0, 0.85),
		2.2,
		true
	)

	# Small glossy spot.
	draw_circle(
		knob_center + Vector2(-10.5, -13.5),
		6.4,
		KNOB_HIGHLIGHT
	)
	draw_circle(
		knob_center + Vector2(-13.0, -16.0),
		2.6,
		Color(1.0, 1.0, 1.0, 0.98)
	)

	# Thin accent ring in the middle of the knob.
	draw_arc(
		knob_center,
		14.0,
		0.0,
		TAU,
		36,
		KNOB_INNER_RING,
		2.0,
		true
	)

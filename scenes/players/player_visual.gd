extends RefCounted

# Shared look for every player on the pitch (No. 8, No. 10, Red #4, Red #5).
# Each player script calls draw_player() from its own _draw() function, so
# all four players share the same polished style without copying code.

const PLAYER_RADIUS := 17.0
const RIM_COLOR := Color("#F8FAFC")
const BOOT_COLOR := Color("#1E293B")
const NUMBER_COLOR := Color("#FFFFFF")
const NUMBER_SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.35)

const SHADOW_OFFSET := Vector2(1.5, 8.5)


static func draw_player(
	canvas: CanvasItem,
	kit_color: Color,
	accent_color: Color,
	shirt_number: int,
	facing_direction: Vector2,
	speed: float,
	ring_color: Color = Color("#7DD3FC"),
	is_selected: bool = false,
	is_sprinting: bool = false
) -> void:

	var time := float(Time.get_ticks_msec()) * 0.001
	var move_ratio := clampf(speed / 200.0, 0.0, 1.0)

	# Selection ring and soft glow sit on the grass under the player.
	if is_selected:
		draw_selection_ring(canvas, facing_direction, ring_color, time)

	draw_ground_shadow(canvas)

	if is_sprinting:
		draw_sprint_glow(canvas, ring_color, time)

	# Tiny running bob so the player feels alive while moving.
	var bob := 0.0

	if move_ratio > 0.05:
		bob = absf(
			sin(time * 11.0 + float(shirt_number) * 1.7)
		) * 1.6 * move_ratio

	canvas.draw_set_transform(Vector2(0.0, -bob), 0.0, Vector2.ONE)

	draw_boots(canvas, shirt_number, move_ratio, time)
	draw_body(canvas, kit_color, accent_color)
	draw_number(canvas, shirt_number)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# SOFT OVAL SHADOW ON THE GRASS

static func draw_ground_shadow(canvas: CanvasItem) -> void:

	canvas.draw_set_transform(SHADOW_OFFSET, 0.0, Vector2(1.0, 0.55))
	canvas.draw_circle(Vector2.ZERO, 19.0, Color(0.0, 0.04, 0.02, 0.15))
	canvas.draw_circle(Vector2.ZERO, 14.5, Color(0.0, 0.04, 0.02, 0.20))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# GLOWING RING + FACING ARROW FOR THE PLAYER YOU CONTROL

static func draw_selection_ring(
	canvas: CanvasItem,
	facing_direction: Vector2,
	ring_color: Color,
	time: float
) -> void:

	var pulse := 0.5 + 0.5 * sin(time * 5.0)
	var radius := 25.5 + pulse * 1.6
	var ring_center := Vector2(0.0, 7.0)

	canvas.draw_set_transform(ring_center, 0.0, Vector2(1.0, 0.56))

	canvas.draw_circle(
		Vector2.ZERO,
		radius + 2.5,
		Color(ring_color.r, ring_color.g, ring_color.b, 0.10)
	)

	canvas.draw_arc(
		Vector2.ZERO,
		radius + 1.0,
		0.0,
		TAU,
		56,
		Color(ring_color.r, ring_color.g, ring_color.b, 0.28),
		5.0,
		true
	)

	canvas.draw_arc(
		Vector2.ZERO,
		radius,
		0.0,
		TAU,
		56,
		Color(ring_color.r, ring_color.g, ring_color.b, 0.95),
		2.6,
		true
	)

	canvas.draw_arc(
		Vector2.ZERO,
		radius - 4.2,
		0.0,
		TAU,
		56,
		Color(1.0, 1.0, 1.0, 0.35),
		1.2,
		true
	)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if facing_direction.length_squared() < 0.001:
		return

	var facing := facing_direction.normalized()
	var marker_center := Vector2(
		facing.x * radius,
		ring_center.y + facing.y * radius * 0.56
	)
	var marker_side := Vector2(-facing.y, facing.x) * 5.2
	var marker_tip := marker_center + facing * 8.0
	var marker_base := marker_center - facing * 2.4

	var marker := PackedVector2Array([
		marker_tip,
		marker_base + marker_side,
		marker_base - marker_side
	])

	var marker_color := Color(
		ring_color.r,
		ring_color.g,
		ring_color.b,
		0.98
	)

	canvas.draw_colored_polygon(marker, marker_color)

	canvas.draw_polyline(
		PackedVector2Array([
			marker_tip,
			marker_base + marker_side,
			marker_base - marker_side,
			marker_tip
		]),
		Color(1.0, 1.0, 1.0, 0.85),
		1.2,
		true
	)


# SOFT GLOW WHILE SPRINTING

static func draw_sprint_glow(
	canvas: CanvasItem,
	ring_color: Color,
	time: float
) -> void:

	var glow := 0.5 + 0.5 * sin(time * 12.0)

	canvas.draw_circle(
		Vector2.ZERO,
		20.5 + glow,
		Color(ring_color.r, ring_color.g, ring_color.b, 0.08 + glow * 0.04)
	)

	canvas.draw_arc(
		Vector2.ZERO,
		18.6,
		0.0,
		TAU,
		48,
		Color(ring_color.r, ring_color.g, ring_color.b, 0.35 + glow * 0.25),
		2.0,
		true
	)


# LITTLE BOOTS THAT STEP WHILE RUNNING

static func draw_boots(
	canvas: CanvasItem,
	shirt_number: int,
	move_ratio: float,
	time: float
) -> void:

	var step := (
		sin(time * 13.0 + float(shirt_number) * 0.9)
		* 1.8
		* move_ratio
	)

	canvas.draw_circle(Vector2(-5.8, 16.0 + step), 3.1, BOOT_COLOR)
	canvas.draw_circle(Vector2(5.8, 16.0 - step), 3.1, BOOT_COLOR)


# SHADED JERSEY WITH KIT STRIPES, COLLAR AND HIGHLIGHTS

static func draw_body(
	canvas: CanvasItem,
	kit_color: Color,
	accent_color: Color
) -> void:

	# White outer rim, like the old player token but cleaner.
	canvas.draw_circle(Vector2.ZERO, PLAYER_RADIUS + 0.3, RIM_COLOR)
	canvas.draw_circle(Vector2.ZERO, 15.2, kit_color)

	# Three vertical kit stripes (all corners stay inside the shirt).
	var stripe_color := Color(
		accent_color.r,
		accent_color.g,
		accent_color.b,
		0.40
	)

	canvas.draw_style_box(
		make_rounded_style(stripe_color, 2),
		Rect2(-3.1, -13.2, 6.2, 26.4)
	)

	canvas.draw_style_box(
		make_rounded_style(stripe_color, 1),
		Rect2(-10.4, -9.0, 2.6, 18.0)
	)

	canvas.draw_style_box(
		make_rounded_style(stripe_color, 1),
		Rect2(7.8, -9.0, 2.6, 18.0)
	)

	# Soft shade along the bottom of the shirt.
	canvas.draw_arc(
		Vector2.ZERO,
		12.2,
		0.18 * PI,
		0.82 * PI,
		28,
		Color(0.0, 0.05, 0.12, 0.22),
		5.5,
		true
	)

	# Glossy highlight on the top-left of the shirt.
	canvas.draw_circle(Vector2(-4.5, -5.2), 8.0, Color(1.0, 1.0, 1.0, 0.08))

	canvas.draw_arc(
		Vector2.ZERO,
		11.8,
		-2.65,
		-1.45,
		20,
		Color(1.0, 1.0, 1.0, 0.42),
		2.4,
		true
	)

	# Small V-neck collar at the top of the shirt.
	canvas.draw_polyline(
		PackedVector2Array([
			Vector2(-4.6, -12.8),
			Vector2(0.0, -8.8),
			Vector2(4.6, -12.8)
		]),
		Color(1.0, 1.0, 1.0, 0.78),
		1.8,
		true
	)

	# Thin dark outer edge so the white rim pops on bright grass.
	canvas.draw_arc(
		Vector2.ZERO,
		PLAYER_RADIUS + 0.3,
		0.0,
		TAU,
		48,
		Color(0.0, 0.0, 0.0, 0.22),
		1.2,
		true
	)


# SHIRT NUMBER WITH A SOFT SHADOW AND SLIGHTLY BOLD STROKE

static func draw_number(canvas: CanvasItem, shirt_number: int) -> void:

	var font: Font = ThemeDB.fallback_font
	var text := str(shirt_number)
	var font_size := 14
	var text_size := font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)
	var text_position := Vector2(-text_size.x / 2.0, 5.2)

	canvas.draw_string(
		font,
		text_position + Vector2(0.0, 1.2),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		NUMBER_SHADOW_COLOR
	)

	# Drawing twice a hair apart makes the small number easier to read.
	canvas.draw_string(
		font,
		text_position + Vector2(-0.35, 0.0),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		NUMBER_COLOR
	)

	canvas.draw_string(
		font,
		text_position + Vector2(0.35, 0.0),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		NUMBER_COLOR
	)


static func make_rounded_style(
	background_color: Color,
	corner_radius: int
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = background_color
	style.corner_radius_top_left = corner_radius
	style.corner_radius_top_right = corner_radius
	style.corner_radius_bottom_left = corner_radius
	style.corner_radius_bottom_right = corner_radius
	style.anti_aliasing = true

	return style

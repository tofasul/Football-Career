extends Node2D

# Pitch dimensions (gameplay uses the same 1800 x 1100 area)
const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

# Off-screen cache (drawn once at startup, then shown as one texture).
# The margin leaves room for corner flags above the pitch and goals outside it.
const CACHE_MARGIN := 64.0
const CACHE_ORIGIN := Vector2(-CACHE_MARGIN, -CACHE_MARGIN)
const CACHE_SIZE := Vector2(
	PITCH_WIDTH + CACHE_MARGIN * 2.0,
	PITCH_HEIGHT + CACHE_MARGIN * 2.0
)

# Grass palette (modern broadcast green)
const GRASS_DARK := Color("#1F7C44")
const GRASS_LIGHT := Color("#28934F")
const GRASS_SHEEN_LIGHT := Color(1.0, 1.0, 1.0, 0.024)
const GRASS_SHEEN_DARK := Color(1.0, 1.0, 1.0, 0.010)
const GRASS_SEAM_COLOR := Color(0.01, 0.08, 0.04, 0.10)
const GRASS_COOL_TINT_TOP := Color(0.03, 0.12, 0.20, 0.10)
const GRASS_COOL_TINT_CLEAR := Color(0.03, 0.12, 0.20, 0.0)
const GRASS_EDGE_SHADOW := Color(0.01, 0.09, 0.05, 0.26)
const GRASS_EDGE_DEPTH := 92.0

# Broadcast lighting pools
const LIGHT_POOL_COLOR := Color(1.0, 1.0, 0.98, 0.075)
const FLOODLIGHT_POOL_COLOR := Color(1.0, 0.97, 0.88, 0.060)
const COOL_POOL_COLOR := Color(0.55, 0.80, 1.0, 0.035)
const LIGHT_POOL_SEGMENTS := 48
const POOL_SEGMENTS := 36
const LIGHT_POOL_RADIUS := 560.0
const CORNER_POOL_RADIUS := 430.0

# Line colours
const LINE_COLOR := Color("#F7FBF5")
const LINE_GLOW_COLOR := Color(0.94, 1.0, 0.96, 0.14)
const LINE_SHADOW_COLOR := Color(0.02, 0.12, 0.06, 0.40)
const LINE_SHADOW_OFFSET := Vector2(2.0, 3.0)
const LINE_GLOW_EXTRA := 7.0
const LINE_SHADOW_EXTRA := 1.5
const NET_COLOR := Color(0.93, 0.97, 0.94, 0.34)
const NET_DIAGONAL_COLOR := Color(0.93, 0.97, 0.94, 0.10)
const GOAL_FRAME_COLOR := Color("#FFFFFF")
const GOAL_FRAME_SHADE := Color(0.62, 0.72, 0.76, 0.95)
const GOAL_RECESS_NEAR := Color(0.05, 0.13, 0.11, 0.55)
const GOAL_RECESS_FAR := Color(0.01, 0.05, 0.05, 0.78)
const GOAL_RECESS_SHEEN := Color(1.0, 1.0, 1.0, 0.035)
const GOAL_POST_GLOW := Color(1.0, 1.0, 1.0, 0.10)
const GOAL_POST_SHADE := Color(0.55, 0.65, 0.68, 0.95)

# Corner flags
const FLAG_POLE_TOP_COLOR := Color("#F8FAFC")
const FLAG_POLE_SHADE := Color("#94A3B8")
const FLAG_POLE_SHADOW := Color(0.0, 0.05, 0.03, 0.18)
const FLAG_POLE_BASE_SHADOW := Color(0.0, 0.05, 0.03, 0.28)
const FLAG_COLOR := Color("#FACC15")
const FLAG_HIGHLIGHT := Color("#FEF08A")
const FLAG_OUTLINE := Color(0.56, 0.38, 0.02, 0.55)
const FLAG_POLE_HEIGHT := 34.0
const FLAG_POLE_WIDTH := 3.4
const FLAG_WIDTH := 25.0
const FLAG_HEIGHT := 16.0

# Pitch markings
const LINE_WIDTH := 5.0
const CENTER_RADIUS := 130.0
const PENALTY_BOX_WIDTH := 180.0
const PENALTY_BOX_HEIGHT := 480.0
const GOAL_AREA_WIDTH := 65.0
const GOAL_AREA_HEIGHT := 240.0
const PENALTY_SPOT_DISTANCE := 110.0
const PENALTY_ARC_RADIUS := 90.0
const PENALTY_ARC_HALF_ANGLE := 0.6797
const CORNER_ARC_RADIUS := 16.0
const GOAL_DEPTH := 24.0
const GOAL_TOP := 430.0
const GOAL_BOTTOM := 670.0

const STRIPE_COUNT := 12
const GRASS_BLADES := 1400
const GRASS_DASHES := 260
const GRASS_TUFTS := 80


# When true this node only paints the grass once inside the cache viewport.
var painter_mode := false
var cache_viewport: SubViewport = null
var cache_ready := false


func _ready() -> void:
	if painter_mode:
		queue_redraw()
		return

	setup_static_cache()


func setup_static_cache() -> void:
	cache_viewport = SubViewport.new()
	cache_viewport.size = Vector2i(int(CACHE_SIZE.x), int(CACHE_SIZE.y))
	cache_viewport.transparent_bg = true
	cache_viewport.disable_3d = true
	cache_viewport.gui_disable_input = true
	cache_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	cache_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(cache_viewport)

	# The painter is a second node using this same script, switched into
	# painter_mode so it only draws the pitch into the viewport once.
	var painter := Node2D.new()
	painter.set_script(get_script())
	painter.set("painter_mode", true)
	painter.position = -CACHE_ORIGIN
	cache_viewport.add_child(painter)

	cache_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	# Wait until the viewport has rendered once, then show its texture.
	await RenderingServer.frame_post_draw
	cache_ready = true
	queue_redraw()


func _draw() -> void:
	if painter_mode:
		draw_pitch_content()
		return

	if not cache_ready or cache_viewport == null:
		return

	var cache_texture := cache_viewport.get_texture()

	if cache_texture == null:
		return

	# One texture draw per frame instead of thousands of shape draws.
	draw_texture_rect(
		cache_texture,
		Rect2(CACHE_ORIGIN, CACHE_SIZE),
		false
	)


func draw_pitch_content() -> void:
	draw_grass()
	draw_lighting_pools()
	draw_grass_blades()
	draw_grass_tufts()
	draw_grass_dashes()
	draw_pitch_edge_shading()

	# Markings: soft shadow, soft glow, then the crisp white top layer.
	draw_markings(
		LINE_SHADOW_COLOR,
		LINE_SHADOW_OFFSET,
		LINE_WIDTH + LINE_SHADOW_EXTRA
	)
	draw_markings(
		LINE_GLOW_COLOR,
		Vector2.ZERO,
		LINE_WIDTH + LINE_GLOW_EXTRA
	)
	draw_markings(LINE_COLOR, Vector2.ZERO, LINE_WIDTH)

	draw_corner_flags()
	draw_goals()


# GRASS

func draw_grass() -> void:
	draw_rect(
		Rect2(0, 0, PITCH_WIDTH, PITCH_HEIGHT),
		GRASS_DARK
	)

	# Alternating mowing stripes in two close shades of green.
	var stripe_width := PITCH_WIDTH / float(STRIPE_COUNT)

	for i in range(STRIPE_COUNT):

		var stripe_color := GRASS_DARK

		if i % 2 == 0:
			stripe_color = GRASS_LIGHT

		var stripe_x := float(i) * stripe_width

		draw_rect(
			Rect2(
				stripe_x,
				0,
				stripe_width + 0.5,
				PITCH_HEIGHT
			),
			stripe_color
		)

		# Soft middle sheen so each stripe looks mown, not flat.
		var sheen_color := GRASS_SHEEN_DARK

		if i % 2 == 0:
			sheen_color = GRASS_SHEEN_LIGHT

		draw_rect(
			Rect2(
				stripe_x + stripe_width * 0.22,
				0,
				stripe_width * 0.56,
				PITCH_HEIGHT
			),
			sheen_color
		)

	# Thin seams between the mowing stripes.
	for i in range(1, STRIPE_COUNT):

		var seam_x := float(i) * stripe_width

		draw_line(
			Vector2(seam_x, 0),
			Vector2(seam_x, PITCH_HEIGHT),
			GRASS_SEAM_COLOR,
			2.0
		)

	# Cool broadcast tint at the top, fading toward the bottom.
	draw_polygon(
		PackedVector2Array([
			Vector2(0, 0),
			Vector2(PITCH_WIDTH, 0),
			Vector2(PITCH_WIDTH, PITCH_HEIGHT),
			Vector2(0, PITCH_HEIGHT)
		]),
		PackedColorArray([
			GRASS_COOL_TINT_TOP,
			GRASS_COOL_TINT_TOP,
			GRASS_COOL_TINT_CLEAR,
			GRASS_COOL_TINT_CLEAR
		])
	)


func draw_lighting_pools() -> void:
	# Very soft bright pool in the middle, like stadium floodlights.
	draw_radial_pool(
		Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT / 2.0),
		LIGHT_POOL_RADIUS,
		LIGHT_POOL_COLOR,
		Vector2.ONE
	)

	# Cooler light over the two wings.
	draw_radial_pool(
		Vector2(150.0, PITCH_HEIGHT / 2.0),
		CORNER_POOL_RADIUS * 0.85,
		COOL_POOL_COLOR,
		Vector2(0.80, 1.15)
	)
	draw_radial_pool(
		Vector2(PITCH_WIDTH - 150.0, PITCH_HEIGHT / 2.0),
		CORNER_POOL_RADIUS * 0.85,
		COOL_POOL_COLOR,
		Vector2(0.80, 1.15)
	)

	# Warm floodlight pools near the four corners.
	draw_radial_pool(
		Vector2(340.0, 150.0),
		CORNER_POOL_RADIUS,
		FLOODLIGHT_POOL_COLOR,
		Vector2(1.25, 0.62)
	)
	draw_radial_pool(
		Vector2(PITCH_WIDTH - 340.0, 150.0),
		CORNER_POOL_RADIUS,
		FLOODLIGHT_POOL_COLOR,
		Vector2(1.25, 0.62)
	)
	draw_radial_pool(
		Vector2(340.0, PITCH_HEIGHT - 150.0),
		CORNER_POOL_RADIUS,
		FLOODLIGHT_POOL_COLOR,
		Vector2(1.25, 0.62)
	)
	draw_radial_pool(
		Vector2(PITCH_WIDTH - 340.0, PITCH_HEIGHT - 150.0),
		CORNER_POOL_RADIUS,
		FLOODLIGHT_POOL_COLOR,
		Vector2(1.25, 0.62)
	)


func draw_radial_pool(
	pool_center: Vector2,
	pool_radius: float,
	pool_color: Color,
	stretch: Vector2
) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var edge_color := Color(
		pool_color.r,
		pool_color.g,
		pool_color.b,
		0.0
	)

	points.append(Vector2.ZERO)
	colors.append(pool_color)

	for i in range(POOL_SEGMENTS + 1):

		var angle := TAU * float(i) / float(POOL_SEGMENTS)

		points.append(
			Vector2(cos(angle), sin(angle)) * pool_radius
		)
		colors.append(edge_color)

	draw_set_transform(pool_center, 0.0, stretch)
	draw_polygon(points, colors)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_grass_blades() -> void:
	# Fine grass texture: tiny light and dark blades, fixed seed so the
	# pitch looks the same every time the game starts.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226

	for _i in range(GRASS_BLADES):

		var blade_x := rng.randf_range(8.0, PITCH_WIDTH - 8.0)
		var blade_y := rng.randf_range(8.0, PITCH_HEIGHT - 8.0)
		var blade_length := rng.randf_range(2.0, 4.8)
		var blade_color := Color(
			0.62,
			0.88,
			0.62,
			rng.randf_range(0.04, 0.12)
		)

		if rng.randf() < 0.52:
			blade_color = Color(
				0.04,
				0.22,
				0.10,
				rng.randf_range(0.06, 0.15)
			)

		draw_line(
			Vector2(blade_x, blade_y),
			Vector2(
				blade_x + rng.randf_range(-1.1, 1.1),
				blade_y - blade_length
			),
			blade_color,
			1.4
		)


func draw_grass_tufts() -> void:
	# Small three-blade tufts add a little depth to the turf.
	var rng := RandomNumberGenerator.new()
	rng.seed = 771209

	for _i in range(GRASS_TUFTS):

		var tuft_x := rng.randf_range(20.0, PITCH_WIDTH - 20.0)
		var tuft_y := rng.randf_range(20.0, PITCH_HEIGHT - 20.0)
		var tuft_color := Color(
			0.05,
			0.26,
			0.12,
			rng.randf_range(0.08, 0.15)
		)
		var tuft_light := Color(
			0.68,
			0.90,
			0.66,
			rng.randf_range(0.05, 0.10)
		)
		var tuft_size := rng.randf_range(4.0, 7.0)

		for blade in range(3):

			var lean := float(blade - 1) * tuft_size * 0.55
			var blade_color := tuft_color

			if blade == 1:
				blade_color = tuft_light

			draw_line(
				Vector2(tuft_x + lean * 0.35, tuft_y),
				Vector2(
					tuft_x + lean,
					tuft_y - tuft_size + absf(lean) * 0.25
				),
				blade_color,
				1.6
			)


func draw_grass_dashes() -> void:
	# Short mown-grass flecks, like a freshly cut broadcast pitch.
	var rng := RandomNumberGenerator.new()
	rng.seed = 551977

	for _i in range(GRASS_DASHES):

		var dash_x := rng.randf_range(10.0, PITCH_WIDTH - 24.0)
		var dash_y := rng.randf_range(10.0, PITCH_HEIGHT - 10.0)
		var dash_length := rng.randf_range(5.0, 12.0)
		var dash_color := Color(
			0.05,
			0.26,
			0.12,
			rng.randf_range(0.05, 0.10)
		)

		if rng.randf() < 0.4:
			dash_color = Color(
				0.72,
				0.92,
				0.70,
				rng.randf_range(0.03, 0.07)
			)

		draw_line(
			Vector2(dash_x, dash_y),
			Vector2(
				dash_x + dash_length,
				dash_y + rng.randf_range(-1.2, 1.2)
			),
			dash_color,
			1.6
		)


func draw_pitch_edge_shading() -> void:
	# Soft dark gradient around the four edges for depth.
	var clear := Color(0.01, 0.09, 0.05, 0.0)
	var depth := GRASS_EDGE_DEPTH

	# Top
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(PITCH_WIDTH, 0.0),
			Vector2(PITCH_WIDTH, depth),
			Vector2(0.0, depth)
		]),
		PackedColorArray([
			GRASS_EDGE_SHADOW,
			GRASS_EDGE_SHADOW,
			clear,
			clear
		])
	)

	# Bottom
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, PITCH_HEIGHT),
			Vector2(PITCH_WIDTH, PITCH_HEIGHT),
			Vector2(PITCH_WIDTH, PITCH_HEIGHT - depth),
			Vector2(0.0, PITCH_HEIGHT - depth)
		]),
		PackedColorArray([
			GRASS_EDGE_SHADOW,
			GRASS_EDGE_SHADOW,
			clear,
			clear
		])
	)

	# Left
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(0.0, PITCH_HEIGHT),
			Vector2(depth, PITCH_HEIGHT),
			Vector2(depth, 0.0)
		]),
		PackedColorArray([
			GRASS_EDGE_SHADOW,
			GRASS_EDGE_SHADOW,
			clear,
			clear
		])
	)

	# Right
	draw_polygon(
		PackedVector2Array([
			Vector2(PITCH_WIDTH, 0.0),
			Vector2(PITCH_WIDTH, PITCH_HEIGHT),
			Vector2(PITCH_WIDTH - depth, PITCH_HEIGHT),
			Vector2(PITCH_WIDTH - depth, 0.0)
		]),
		PackedColorArray([
			GRASS_EDGE_SHADOW,
			GRASS_EDGE_SHADOW,
			clear,
			clear
		])
	)


# PITCH MARKINGS

func draw_markings(
	line_color: Color,
	line_offset: Vector2,
	line_width: float
) -> void:
	draw_set_transform(line_offset, 0.0, Vector2.ONE)

	var center := Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT / 2.0)

	# Outer boundary
	draw_rect(
		Rect2(0, 0, PITCH_WIDTH, PITCH_HEIGHT),
		line_color,
		false,
		line_width
	)

	# Halfway line
	draw_line(
		Vector2(PITCH_WIDTH / 2.0, 0),
		Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT),
		line_color,
		line_width
	)

	# Center circle
	draw_arc(
		center,
		CENTER_RADIUS,
		0.0,
		TAU,
		72,
		line_color,
		line_width,
		true
	)

	# Center spot
	draw_circle(center, 7.0, line_color)

	# Penalty areas
	var box_y := (PITCH_HEIGHT - PENALTY_BOX_HEIGHT) / 2.0

	draw_rect(
		Rect2(0, box_y, PENALTY_BOX_WIDTH, PENALTY_BOX_HEIGHT),
		line_color,
		false,
		line_width
	)

	draw_rect(
		Rect2(
			PITCH_WIDTH - PENALTY_BOX_WIDTH,
			box_y,
			PENALTY_BOX_WIDTH,
			PENALTY_BOX_HEIGHT
		),
		line_color,
		false,
		line_width
	)

	# Goal areas
	var goal_area_y := (PITCH_HEIGHT - GOAL_AREA_HEIGHT) / 2.0

	draw_rect(
		Rect2(0, goal_area_y, GOAL_AREA_WIDTH, GOAL_AREA_HEIGHT),
		line_color,
		false,
		line_width
	)

	draw_rect(
		Rect2(
			PITCH_WIDTH - GOAL_AREA_WIDTH,
			goal_area_y,
			GOAL_AREA_WIDTH,
			GOAL_AREA_HEIGHT
		),
		line_color,
		false,
		line_width
	)

	# Penalty spots and arcs outside the boxes
	var left_spot := Vector2(PENALTY_SPOT_DISTANCE, PITCH_HEIGHT / 2.0)
	var right_spot := Vector2(
		PITCH_WIDTH - PENALTY_SPOT_DISTANCE,
		PITCH_HEIGHT / 2.0
	)

	draw_circle(left_spot, 6.0, line_color)
	draw_circle(right_spot, 6.0, line_color)

	draw_arc(
		left_spot,
		PENALTY_ARC_RADIUS,
		-PENALTY_ARC_HALF_ANGLE,
		PENALTY_ARC_HALF_ANGLE,
		24,
		line_color,
		line_width,
		true
	)

	draw_arc(
		right_spot,
		PENALTY_ARC_RADIUS,
		PI - PENALTY_ARC_HALF_ANGLE,
		PI + PENALTY_ARC_HALF_ANGLE,
		24,
		line_color,
		line_width,
		true
	)

	# Corner arcs
	var corner_width := line_width * 0.8

	draw_arc(
		Vector2(0, 0),
		CORNER_ARC_RADIUS,
		0.0,
		PI / 2.0,
		12,
		line_color,
		corner_width,
		true
	)

	draw_arc(
		Vector2(PITCH_WIDTH, 0),
		CORNER_ARC_RADIUS,
		PI / 2.0,
		PI,
		12,
		line_color,
		corner_width,
		true
	)

	draw_arc(
		Vector2(PITCH_WIDTH, PITCH_HEIGHT),
		CORNER_ARC_RADIUS,
		PI,
		PI * 1.5,
		12,
		line_color,
		corner_width,
		true
	)

	draw_arc(
		Vector2(0, PITCH_HEIGHT),
		CORNER_ARC_RADIUS,
		PI * 1.5,
		TAU,
		12,
		line_color,
		corner_width,
		true
	)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# CORNER FLAGS

func draw_corner_flags() -> void:
	var corners: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(PITCH_WIDTH, 0.0),
		Vector2(PITCH_WIDTH, PITCH_HEIGHT),
		Vector2(0.0, PITCH_HEIGHT)
	]

	for corner in corners:

		var flag_direction := 1.0

		if corner.x > PITCH_WIDTH / 2.0:
			flag_direction = -1.0

		draw_corner_flag(corner, flag_direction)


func draw_corner_flag(
	corner: Vector2,
	flag_direction: float
) -> void:
	var pole_top := corner + Vector2(0.0, -FLAG_POLE_HEIGHT)

	# Soft oval shadow on the grass at the foot of the pole.
	draw_set_transform(
		corner + Vector2(4.0, 3.5),
		0.0,
		Vector2(1.0, 0.52)
	)
	draw_circle(Vector2.ZERO, 7.5, FLAG_POLE_BASE_SHADOW)
	draw_circle(Vector2.ZERO, 4.2, FLAG_POLE_BASE_SHADOW)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Thin shadow of the flag and pole.
	draw_line(
		corner + Vector2(2.2, 0.0),
		pole_top + Vector2(3.0, 2.0),
		FLAG_POLE_SHADOW,
		2.2,
		true
	)

	# Waving pennant fabric.
	var flag_points := PackedVector2Array([
		pole_top + Vector2(0.0, 0.0),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.45, -1.6),
		pole_top + Vector2(flag_direction * FLAG_WIDTH, 3.0),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.52, 8.2),
		pole_top + Vector2(0.0, FLAG_HEIGHT)
	])

	draw_colored_polygon(flag_points, FLAG_COLOR)

	# Bright top wave of the fabric.
	var highlight_points := PackedVector2Array([
		pole_top + Vector2(0.0, 1.4),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.44, 0.1),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.84, 2.8),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.46, 3.5),
		pole_top + Vector2(0.0, 5.4)
	])

	draw_colored_polygon(highlight_points, FLAG_HIGHLIGHT)

	# Soft outline to keep the flag crisp over the grass.
	var outline_points := PackedVector2Array([
		pole_top + Vector2(0.0, 0.0),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.45, -1.6),
		pole_top + Vector2(flag_direction * FLAG_WIDTH, 3.0),
		pole_top + Vector2(flag_direction * FLAG_WIDTH * 0.52, 8.2),
		pole_top + Vector2(0.0, FLAG_HEIGHT),
		pole_top + Vector2(0.0, 0.0)
	])

	draw_polyline(outline_points, FLAG_OUTLINE, 1.4, true)

	# Pole shade, bright pole, and a small golden finial.
	draw_line(
		corner + Vector2(1.0, 0.0),
		pole_top + Vector2(1.0, 0.0),
		FLAG_POLE_SHADE,
		FLAG_POLE_WIDTH,
		true
	)
	draw_line(
		corner + Vector2(-0.4, 0.0),
		pole_top + Vector2(-0.4, 0.0),
		FLAG_POLE_TOP_COLOR,
		FLAG_POLE_WIDTH * 0.55,
		true
	)
	draw_circle(pole_top, 3.0, FLAG_OUTLINE)
	draw_circle(pole_top, 2.2, FLAG_COLOR)
	draw_circle(
		pole_top + Vector2(-0.6, -0.7),
		0.9,
		FLAG_HIGHLIGHT
	)

	# Small base cap where the pole meets the corner.
	draw_circle(corner, 3.2, FLAG_POLE_SHADE)
	draw_circle(corner + Vector2(-0.5, -0.6), 1.9, FLAG_POLE_TOP_COLOR)


# GOALS

func draw_goals() -> void:
	var goal_height := GOAL_BOTTOM - GOAL_TOP

	draw_goal(
		Rect2(-GOAL_DEPTH, GOAL_TOP, GOAL_DEPTH, goal_height),
		-GOAL_DEPTH,
		true
	)

	draw_goal(
		Rect2(PITCH_WIDTH, GOAL_TOP, GOAL_DEPTH, goal_height),
		PITCH_WIDTH + GOAL_DEPTH,
		false
	)


func draw_goal(
	rect: Rect2,
	back_x: float,
	on_left_side: bool
) -> void:
	var goal_line_x := 0.0

	if not on_left_side:
		goal_line_x = PITCH_WIDTH

	var top_y := rect.position.y
	var bottom_y := rect.end.y

	# 1) Dark recess behind the net, lit near the goal line and darker
	#    toward the back of the goal.
	draw_polygon(
		PackedVector2Array([
			Vector2(goal_line_x, top_y),
			Vector2(goal_line_x, bottom_y),
			Vector2(back_x, bottom_y),
			Vector2(back_x, top_y)
		]),
		PackedColorArray([
			GOAL_RECESS_NEAR,
			GOAL_RECESS_NEAR,
			GOAL_RECESS_FAR,
			GOAL_RECESS_FAR
		])
	)

	# Soft light sweep inside the recess.
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(goal_line_x, top_y),
			Vector2(lerpf(goal_line_x, back_x, 0.65), top_y),
			Vector2(lerpf(goal_line_x, back_x, 0.35), bottom_y),
			Vector2(goal_line_x, bottom_y)
		]),
		GOAL_RECESS_SHEEN
	)

	# 2) Net mesh: vertical, horizontal and diagonal threads.
	var column_x := rect.position.x + 6.0

	while column_x < rect.end.x:

		draw_line(
			Vector2(column_x, top_y),
			Vector2(column_x, bottom_y),
			NET_COLOR,
			1.0
		)
		column_x += 6.0

	var row_y := top_y + 8.0

	while row_y < bottom_y:

		draw_line(
			Vector2(rect.position.x, row_y),
			Vector2(rect.end.x, row_y),
			NET_COLOR,
			1.0
		)
		row_y += 8.0

	# Fine diagonal weave, clipped neatly inside the goal.
	var diagonal_step := 14.0
	var diagonal_y := 0.0
	var goal_height := rect.size.y
	var goal_width := rect.size.x
	var shift := -goal_height

	while shift < goal_width:

		diagonal_y = maxf(0.0, shift)
		var diagonal_end_y := minf(goal_height, goal_width + shift)

		if diagonal_end_y > diagonal_y + 0.5:

			var world_y_start := top_y + diagonal_y
			var world_y_end := top_y + diagonal_end_y
			var world_x_start := rect.position.x - shift + diagonal_y
			var world_x_end := rect.position.x - shift + diagonal_end_y

			draw_line(
				Vector2(world_x_start, world_y_start),
				Vector2(world_x_end, world_y_end),
				NET_DIAGONAL_COLOR,
				1.0
			)

		shift += diagonal_step

	# 3) White frame with a soft shaded under-edge.
	# Back bar
	draw_line(
		Vector2(back_x, top_y),
		Vector2(back_x, bottom_y),
		GOAL_FRAME_SHADE,
		5.6,
		true
	)
	draw_line(
		Vector2(back_x, top_y + 1.0),
		Vector2(back_x, bottom_y - 1.0),
		GOAL_FRAME_COLOR,
		3.6,
		true
	)

	# Top side bar
	draw_line(
		Vector2(rect.position.x, top_y),
		Vector2(rect.end.x, top_y),
		GOAL_FRAME_SHADE,
		5.2,
		true
	)
	draw_line(
		Vector2(rect.position.x, top_y),
		Vector2(rect.end.x, top_y),
		GOAL_FRAME_COLOR,
		3.2,
		true
	)

	# Bottom side bar
	draw_line(
		Vector2(rect.position.x, bottom_y),
		Vector2(rect.end.x, bottom_y),
		GOAL_FRAME_SHADE,
		5.2,
		true
	)
	draw_line(
		Vector2(rect.position.x, bottom_y),
		Vector2(rect.end.x, bottom_y),
		GOAL_FRAME_COLOR,
		3.2,
		true
	)

	# Back corners of the frame.
	draw_circle(Vector2(back_x, top_y), 2.8, GOAL_FRAME_SHADE)
	draw_circle(Vector2(back_x, top_y - 0.3), 2.1, GOAL_FRAME_COLOR)
	draw_circle(Vector2(back_x, bottom_y), 2.8, GOAL_FRAME_SHADE)
	draw_circle(Vector2(back_x, bottom_y - 0.3), 2.1, GOAL_FRAME_COLOR)

	# 4) Goal posts on the goal line.
	draw_goal_post(goal_line_x, top_y)
	draw_goal_post(goal_line_x, bottom_y)


func draw_goal_post(
	goal_line_x: float,
	post_y: float
) -> void:
	var post_center := Vector2(goal_line_x, post_y)

	# Soft glow around the post.
	draw_circle(post_center, 9.5, GOAL_POST_GLOW)

	# Shaded base and bright top-left highlight.
	draw_circle(post_center, 5.6, GOAL_POST_SHADE)
	draw_circle(
		post_center + Vector2(-0.5, -0.6),
		4.4,
		GOAL_FRAME_COLOR
	)
	draw_circle(
		post_center + Vector2(-1.7, -1.9),
		1.5,
		Color(1.0, 1.0, 1.0, 1.0)
	)

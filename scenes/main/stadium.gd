extends Node2D

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

const MARGIN := 650.0
const STAND_DEPTH := 400.0

# Off-screen cache (drawn once at startup, then shown as one texture).
# The padding keeps the soft floodlight halos from being clipped.
const CACHE_PADDING := 100.0
const CACHE_ORIGIN := Vector2(-MARGIN - CACHE_PADDING, -MARGIN - CACHE_PADDING)
const CACHE_SIZE := Vector2(
	PITCH_WIDTH + (MARGIN + CACHE_PADDING) * 2.0,
	PITCH_HEIGHT + (MARGIN + CACHE_PADDING) * 2.0
)
const CROWD_ROWS := 4
const CROWD_SPACING := 85.0
const CROWD_BODY_RADIUS := 5.2
const CROWD_HEAD_RADIUS := 2.4

const CROWD_COLORS: Array[Color] = [
	Color("#D94141"),
	Color("#2475E8"),
	Color("#F2C94C"),
	Color("#F2F2F2"),
	Color("#36A66B"),
	Color("#A66BE0"),
	Color("#E67E22"),
	Color("#38A6A6")
]

const CROWD_SKIN_COLORS: Array[Color] = [
	Color("#FFD9B8"),
	Color("#F2C29B"),
	Color("#D9A074"),
	Color("#B87C50"),
	Color("#8C5A36"),
	Color("#6B4228")
]

const AD_COLORS: Array[Color] = [
	Color("#2475E8"),
	Color("#D94141"),
	Color("#E5B83D"),
	Color("#168C65"),
	Color("#713DB5"),
	Color("#E7E7E7")
]

const AD_TEXT_COLORS: Array[Color] = [
	Color.WHITE,
	Color.WHITE,
	Color("#1B2A33"),
	Color.WHITE,
	Color.WHITE,
	Color("#1B2A33")
]

const AD_TEXTS: Array[String] = [
	"FOOTBALL CAREER",
	"MATCH DAY",
	"PLAY",
	"SCORE!",
	"FOOTBALL CAREER",
	"KICK OFF"
]

const TOP_BANNER_TEXT := "FOOTBALL CAREER STADIUM"
const BOTTOM_BANNER_TEXT := "MATCH DAY LIVE"

var stands: Array[Rect2] = []
var crowd_positions: Array[Vector2] = []
var crowd_colors: Array[Color] = []
var crowd_skins: Array[Color] = []

# When true this node only paints the stadium once inside the cache viewport.
var painter_mode := false
var cache_viewport: SubViewport = null
var cache_ready := false


func _ready() -> void:
	build_stands()

	if painter_mode:
		queue_redraw()
		return

	setup_static_cache()


func build_stands() -> void:
	stands = [
		Rect2(0, -650, PITCH_WIDTH, 400),
		Rect2(0, 1350, PITCH_WIDTH, 400),
		Rect2(-650, 0, 400, PITCH_HEIGHT),
		Rect2(2050, 0, 400, PITCH_HEIGHT)
	]

	generate_crowd()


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
	# painter_mode so it only draws the stadium into the viewport once.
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


func generate_crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261215

	for rect in stands:
		var horizontal: bool = rect.size.x > rect.size.y

		if horizontal:
			for x in range(12, int(rect.size.x - 10), 17):
				for row in range(CROWD_ROWS):
					var pos := Vector2(
						rect.position.x + x,
						rect.position.y + 35 + row * CROWD_SPACING
					)
					add_fan(pos, rng)
		else:
			for y in range(12, int(rect.size.y - 10), 17):
				for row in range(CROWD_ROWS):
					var pos := Vector2(
						rect.position.x + 35 + row * CROWD_SPACING,
						rect.position.y + y
					)
					add_fan(pos, rng)


func add_fan(pos: Vector2, rng: RandomNumberGenerator) -> void:
	crowd_positions.append(pos)
	crowd_colors.append(
		CROWD_COLORS[rng.randi_range(0, CROWD_COLORS.size() - 1)]
	)
	crowd_skins.append(
		CROWD_SKIN_COLORS[rng.randi_range(0, CROWD_SKIN_COLORS.size() - 1)]
	)


func _draw() -> void:
	if painter_mode:
		draw_stadium_content()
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


func draw_stadium_content() -> void:
	draw_stadium_floor()
	draw_track_shadow()
	draw_running_track()

	for rect in stands:
		draw_stand(rect)

	draw_crowd()
	draw_aisles()

	for rect in stands:
		draw_stand_frame(rect)

	draw_advertising_boards()
	draw_pitch_barriers()
	draw_entrances()
	draw_floodlight_beams()
	draw_floodlights()


# STADIUM FLOOR

func draw_stadium_floor() -> void:
	var stadium_rect := Rect2(
		-MARGIN,
		-MARGIN,
		PITCH_WIDTH + MARGIN * 2,
		PITCH_HEIGHT + MARGIN * 2
	)

	draw_rect(stadium_rect, Color("#131E25"))
	draw_rect(
		Rect2(
			-MARGIN + 30,
			-MARGIN + 30,
			PITCH_WIDTH + MARGIN * 2 - 60,
			PITCH_HEIGHT + MARGIN * 2 - 60
		),
		Color("#1A2730")
	)
	draw_rect(stadium_rect, Color("#52616B"), false, 14.0)
	draw_rect(
		stadium_rect.grow(-10.0),
		Color(1.0, 1.0, 1.0, 0.06),
		false,
		2.0
	)


# RUNNING TRACK

func draw_track_shadow() -> void:
	draw_colored_polygon(
		rounded_rect_points(
			Rect2(-256, -256, 2320, 1620),
			222.0
		),
		Color(0.0, 0.0, 0.0, 0.28)
	)


func draw_running_track() -> void:
	var outer := Rect2(-230, -230, 2260, 1560)
	var inner := Rect2(-25, -25, 1850, 1150)

	var outer_radius := 200.0
	var inner_radius := 175.0

	# Red track
	draw_colored_polygon(
		rounded_rect_points(outer, outer_radius),
		Color("#B2353A")
	)

	# Inner green apron (matches the pitch grass)
	draw_colored_polygon(
		rounded_rect_points(inner, inner_radius),
		Color("#1F7C44")
	)

	# Subtle inner edge shadow on the track around the green area.
	var apron_shadow := rounded_rect_points(
		Rect2(-34, -34, 1868, 1168),
		182.0
	)
	apron_shadow.append(apron_shadow[0])
	draw_polyline(apron_shadow, Color(0.0, 0.0, 0.0, 0.22), 10.0)

	# Eight continuous running lanes
	for i in range(9):
		var t := float(i) / 8.0

		var lane_rect := Rect2(
			outer.position.lerp(inner.position, t),
			outer.size.lerp(inner.size, t)
		)

		var lane_radius := lerpf(
			outer_radius,
			inner_radius,
			t
		)

		var lane_points := rounded_rect_points(
			lane_rect,
			lane_radius
		)

		lane_points.append(lane_points[0])

		draw_polyline(
			lane_points,
			Color(0.96, 0.91, 0.87, 0.92),
			3.0
		)

	# Chequered finish line on the top straight.
	var square := 8.0
	var finish_x := 892.0
	var finish_row := 0
	var finish_y := -230.0

	while finish_y < -25.0:
		for column in range(2):
			var square_color := Color.WHITE

			if (finish_row + column) % 2 == 1:
				square_color = Color("#151F26")

			draw_rect(
				Rect2(
					finish_x + column * square,
					finish_y,
					square,
					minf(square, -25.0 - finish_y)
				),
				square_color
			)

		finish_y += square
		finish_row += 1


func rounded_rect_points(
	rect: Rect2,
	radius: float
) -> PackedVector2Array:

	var points := PackedVector2Array()

	var centers: Array[Vector2] = [
		Vector2(rect.end.x - radius, rect.position.y + radius),
		Vector2(rect.end.x - radius, rect.end.y - radius),
		Vector2(rect.position.x + radius, rect.end.y - radius),
		Vector2(rect.position.x + radius, rect.position.y + radius)
	]

	for corner in range(4):
		var start_angle := -PI / 2.0 + corner * PI / 2.0

		for step in range(13):
			var angle := start_angle + (PI / 2.0) * step / 12.0

			points.append(
				centers[corner] +
				Vector2(cos(angle), sin(angle)) * radius
			)

	return points


# STANDS

func draw_stand(rect: Rect2) -> void:
	draw_rect(rect, Color("#2A3740"))

	var horizontal: bool = rect.size.x > rect.size.y

	for i in range(CROWD_ROWS):
		var row_inset := 20.0 + i * CROWD_SPACING
		var row_rect := rect
		var row_color := Color("#3D4D58")

		if i % 2 == 1:
			row_color = Color("#455763")

		if horizontal:
			row_rect.position.y += row_inset
			row_rect.size.y = 55.0
		else:
			row_rect.position.x += row_inset
			row_rect.size.x = 55.0

		# Step riser at the back of each row.
		draw_rect(
			Rect2(
				row_rect.position + Vector2(0.0, 2.0),
				Vector2(row_rect.size.x, 7.0)
			) if horizontal else Rect2(
				row_rect.position + Vector2(2.0, 0.0),
				Vector2(7.0, row_rect.size.y)
			),
			Color(0.0, 0.0, 0.0, 0.16)
		)

		draw_rect(row_rect, row_color)

		# Small bright edge along the front of the row.
		if horizontal:
			draw_line(
				Vector2(row_rect.position.x, row_rect.position.y),
				Vector2(row_rect.end.x, row_rect.position.y),
				Color(1.0, 1.0, 1.0, 0.08),
				2.0
			)
		else:
			draw_line(
				Vector2(row_rect.position.x, row_rect.position.y),
				Vector2(row_rect.position.x, row_rect.end.y),
				Color(1.0, 1.0, 1.0, 0.08),
				2.0
			)


func draw_crowd() -> void:
	for i in range(crowd_positions.size()):
		var pos := crowd_positions[i]
		draw_circle(pos, CROWD_BODY_RADIUS, crowd_colors[i])

	for i in range(crowd_positions.size()):
		var pos := crowd_positions[i]
		draw_circle(
			pos + Vector2(-1.5, -1.8),
			CROWD_HEAD_RADIUS,
			crowd_skins[i]
		)


func draw_aisles() -> void:
	for rect in stands:
		var horizontal: bool = rect.size.x > rect.size.y

		if horizontal:
			var aisle_x := rect.position.x + 280.0

			while aisle_x < rect.end.x - 80.0:
				draw_rect(
					Rect2(
						aisle_x,
						rect.position.y + 8.0,
						18.0,
						rect.size.y - 16.0
					),
					Color("#17222A")
				)

				var step_y := rect.position.y + 28.0
				while step_y < rect.end.y - 12.0:
					draw_line(
						Vector2(aisle_x + 2.0, step_y),
						Vector2(aisle_x + 16.0, step_y),
						Color(1.0, 1.0, 1.0, 0.07),
						1.5
					)
					step_y += 24.0

				aisle_x += 280.0
		else:
			var aisle_y := rect.position.y + 230.0

			while aisle_y < rect.end.y - 70.0:
				draw_rect(
					Rect2(
						rect.position.x + 8.0,
						aisle_y,
						rect.size.x - 16.0,
						18.0
					),
					Color("#17222A")
				)

				var step_x := rect.position.x + 28.0
				while step_x < rect.end.x - 12.0:
					draw_line(
						Vector2(step_x, aisle_y + 2.0),
						Vector2(step_x, aisle_y + 16.0),
						Color(1.0, 1.0, 1.0, 0.07),
						1.5
					)
					step_x += 24.0

				aisle_y += 230.0


func draw_stand_frame(rect: Rect2) -> void:
	var horizontal: bool = rect.size.x > rect.size.y

	# Dark front wall facing the pitch with a gold trim line.
	if horizontal:
		var top_stand: bool = rect.position.y < 0.0
		var front_y := rect.position.y

		if top_stand:
			front_y = rect.end.y - 22.0

		draw_rect(
			Rect2(rect.position.x, front_y, rect.size.x, 22.0),
			Color("#13202A")
		)

		# Gold trim on the pitch-facing edge of the front wall.
		var trim_y := rect.position.y
		var shadow_y := trim_y + 5.0

		if top_stand:
			trim_y = rect.end.y
			shadow_y = trim_y - 5.0

		# Soft gold glow under the trim line.
		draw_line(
			Vector2(rect.position.x, trim_y),
			Vector2(rect.end.x, trim_y),
			Color(0.89, 0.69, 0.24, 0.20),
			9.0
		)

		draw_line(
			Vector2(rect.position.x, trim_y),
			Vector2(rect.end.x, trim_y),
			Color("#E2B13C"),
			3.0
		)

		draw_line(
			Vector2(rect.position.x, shadow_y),
			Vector2(rect.end.x, shadow_y),
			Color(0.0, 0.0, 0.0, 0.30),
			2.0
		)

		# Banner over the middle of each horizontal stand.
		var banner_width := 520.0
		var banner_y := front_y + 20.0

		if not top_stand:
			banner_width = 420.0
		else:
			banner_y = front_y - 26.0

		var banner_rect := Rect2(
			rect.position.x + (rect.size.x - banner_width) / 2.0,
			banner_y,
			banner_width,
			26.0
		)

		# Soft glow behind the banner.
		draw_rect(
			banner_rect.grow(3.0),
			Color(0.27, 0.62, 0.95, 0.18)
		)

		draw_rect(banner_rect, Color("#11395F"))

		# Glass sheen across the top half of the banner.
		draw_rect(
			Rect2(
				banner_rect.position.x + 8.0,
				banner_rect.position.y + 1.0,
				banner_rect.size.x - 16.0,
				9.0
			),
			Color(1.0, 1.0, 1.0, 0.09)
		)

		draw_rect(
			banner_rect,
			Color(1.0, 1.0, 1.0, 0.55),
			false,
			2.0
		)
		draw_rect(
			Rect2(
				banner_rect.position.x,
				banner_rect.position.y,
				8.0,
				banner_rect.size.y
			),
			Color("#D93636")
		)
		draw_rect(
			Rect2(
				banner_rect.end.x - 8.0,
				banner_rect.position.y,
				8.0,
				banner_rect.size.y
			),
			Color("#2475E8")
		)

		var banner_text := BOTTOM_BANNER_TEXT

		if top_stand:
			banner_text = TOP_BANNER_TEXT

		draw_string(
			ThemeDB.fallback_font,
			Vector2(banner_rect.position.x + 1.0, banner_rect.position.y + 19.0),
			banner_text,
			HORIZONTAL_ALIGNMENT_CENTER,
			banner_rect.size.x,
			13,
			Color(0.0, 0.0, 0.0, 0.45)
		)

		draw_string(
			ThemeDB.fallback_font,
			Vector2(banner_rect.position.x, banner_rect.position.y + 18.0),
			banner_text,
			HORIZONTAL_ALIGNMENT_CENTER,
			banner_rect.size.x,
			13,
			Color.WHITE
		)
	else:
		var left_stand: bool = rect.position.x < 0.0
		var front_x := rect.position.x

		if left_stand:
			front_x = rect.end.x - 22.0

		draw_rect(
			Rect2(front_x, rect.position.y, 22.0, rect.size.y),
			Color("#13202A")
		)

		# Gold trim on the pitch-facing edge of the front wall.
		var trim_x := rect.position.x
		var shadow_x := trim_x + 5.0

		if left_stand:
			trim_x = rect.end.x
			shadow_x = trim_x - 5.0

		# Soft gold glow under the trim line.
		draw_line(
			Vector2(trim_x, rect.position.y),
			Vector2(trim_x, rect.end.y),
			Color(0.89, 0.69, 0.24, 0.20),
			9.0
		)

		draw_line(
			Vector2(trim_x, rect.position.y),
			Vector2(trim_x, rect.end.y),
			Color("#E2B13C"),
			3.0
		)

		draw_line(
			Vector2(shadow_x, rect.position.y),
			Vector2(shadow_x, rect.end.y),
			Color(0.0, 0.0, 0.0, 0.30),
			2.0
		)

	# Outer frame of the stand.
	draw_rect(rect, Color("#82919B"), false, 5.0)


# ADVERTISING BOARDS

func draw_advertising_boards() -> void:
	draw_ad_strip(Rect2(0, -255, PITCH_WIDTH, 21), true)
	draw_ad_strip(Rect2(0, 1334, PITCH_WIDTH, 21), true)
	draw_ad_strip(Rect2(-255, 0, 21, PITCH_HEIGHT), false)
	draw_ad_strip(Rect2(2034, 0, 21, PITCH_HEIGHT), false)


func draw_ad_strip(rect: Rect2, horizontal: bool) -> void:
	# Dark frame behind the LED boards.
	draw_rect(rect.grow(3.0), Color(0.02, 0.04, 0.06, 0.90))

	var segments := 12
	var segment_length: float = (
		rect.size.x if horizontal else rect.size.y
	) / segments

	for i in range(segments):
		var segment := rect

		if horizontal:
			segment.position.x += i * segment_length
			segment.size.x = segment_length - 3.0
		else:
			segment.position.y += i * segment_length
			segment.size.y = segment_length - 3.0

		var color: Color = AD_COLORS[i % AD_COLORS.size()]
		var text_color: Color = AD_TEXT_COLORS[i % AD_TEXT_COLORS.size()]
		var text: String = AD_TEXTS[i % AD_TEXTS.size()]

		# Coloured LED glow spilling onto the dark frame.
		draw_rect(
			segment.grow(2.0),
			Color(color.r, color.g, color.b, 0.28)
		)

		draw_rect(segment, color)

		# Light sheen along the top/left of each LED board.
		if horizontal:
			draw_rect(
				Rect2(
					segment.position.x,
					segment.position.y,
					segment.size.x,
					2.5
				),
				Color(1.0, 1.0, 1.0, 0.26)
			)

			# Thin shade along the bottom edge.
			draw_rect(
				Rect2(
					segment.position.x,
					segment.end.y - 3.0,
					segment.size.x,
					3.0
				),
				Color(0.0, 0.0, 0.0, 0.16)
			)

			draw_string(
				ThemeDB.fallback_font,
				Vector2(
					segment.position.x + 1.0,
					segment.position.y + 16.5
				),
				text,
				HORIZONTAL_ALIGNMENT_CENTER,
				segment.size.x,
				11,
				Color(0.0, 0.0, 0.0, 0.35)
			)

			draw_string(
				ThemeDB.fallback_font,
				Vector2(segment.position.x, segment.position.y + 15.5),
				text,
				HORIZONTAL_ALIGNMENT_CENTER,
				segment.size.x,
				11,
				text_color
			)
		else:
			draw_rect(
				Rect2(
					segment.position.x,
					segment.position.y,
					2.5,
					segment.size.y
				),
				Color(1.0, 1.0, 1.0, 0.26)
			)

			# Thin shade along the right edge.
			draw_rect(
				Rect2(
					segment.end.x - 3.0,
					segment.position.y,
					3.0,
					segment.size.y
				),
				Color(0.0, 0.0, 0.0, 0.16)
			)

			# Rotated text so side boards read along the pitch.
			draw_set_transform(
				Vector2(
					segment.position.x + segment.size.x / 2.0,
					segment.position.y + segment.size.y / 2.0
				),
				-PI / 2.0,
				Vector2.ONE
			)

			draw_string(
				ThemeDB.fallback_font,
				Vector2(-segment.size.y / 2.0 + 1.0, 5.0),
				text,
				HORIZONTAL_ALIGNMENT_CENTER,
				segment.size.y,
				11,
				Color(0.0, 0.0, 0.0, 0.35)
			)

			draw_string(
				ThemeDB.fallback_font,
				Vector2(-segment.size.y / 2.0, 4.0),
				text,
				HORIZONTAL_ALIGNMENT_CENTER,
				segment.size.y,
				11,
				text_color
			)

			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# PITCH BARRIERS, ENTRANCES, FLOODLIGHTS

func draw_pitch_barriers() -> void:
	var c := Color("#D9E0E3")
	var shadow := Color(0.0, 0.0, 0.0, 0.35)

	# Faint cool glow around the barrier rails.
	var rail_glow := Color(0.85, 0.93, 1.0, 0.10)

	draw_line(
		Vector2(-30, -31),
		Vector2(PITCH_WIDTH + 30, -31),
		rail_glow,
		11.0
	)
	draw_line(
		Vector2(-30, PITCH_HEIGHT + 31),
		Vector2(PITCH_WIDTH + 30, PITCH_HEIGHT + 31),
		rail_glow,
		11.0
	)
	draw_line(
		Vector2(-31, -30),
		Vector2(-31, PITCH_HEIGHT + 30),
		rail_glow,
		11.0
	)
	draw_line(
		Vector2(PITCH_WIDTH + 31, -30),
		Vector2(PITCH_WIDTH + 31, PITCH_HEIGHT + 30),
		rail_glow,
		11.0
	)

	# Shadow first, then the bright barrier on top.
	for rail_offset in [Vector2(0, 3), Vector2.ZERO]:
		var color := c

		if rail_offset.y > 0.0:
			color = shadow

		draw_line(
			Vector2(-30, -31) + rail_offset,
			Vector2(PITCH_WIDTH + 30, -31) + rail_offset,
			color,
			5.0
		)
		draw_line(
			Vector2(-30, PITCH_HEIGHT + 31) + rail_offset,
			Vector2(PITCH_WIDTH + 30, PITCH_HEIGHT + 31) + rail_offset,
			color,
			5.0
		)
		draw_line(
			Vector2(-31, -30) + rail_offset,
			Vector2(-31, PITCH_HEIGHT + 30) + rail_offset,
			color,
			5.0
		)
		draw_line(
			Vector2(PITCH_WIDTH + 31, -30) + rail_offset,
			Vector2(PITCH_WIDTH + 31, PITCH_HEIGHT + 30) + rail_offset,
			color,
			5.0
		)


func draw_entrances() -> void:
	var entrances: Array[Rect2] = [
		Rect2(820, -630, 160, 38),
		Rect2(820, 1750, 160, 38),
		Rect2(-630, 470, 38, 160),
		Rect2(2492, 470, 38, 160)
	]

	for entrance in entrances:
		draw_rect(entrance, Color("#0D161C"))
		draw_rect(entrance, Color("#3A4A56"), false, 2.0)

		# Small warm light above the tunnel.
		var light_position := entrance.position + entrance.size / 2.0

		if entrance.size.x < entrance.size.y:
			light_position = Vector2(entrance.end.x - 8.0, entrance.position.y + 20.0)
		else:
			light_position = Vector2(entrance.position.x + 20.0, entrance.end.y - 8.0)

		draw_circle(light_position, 5.0, Color(1.0, 0.95, 0.8, 0.22))
		draw_circle(light_position, 2.5, Color(1.0, 0.95, 0.8, 0.9))


func draw_floodlights() -> void:
	var corners: Array[Vector2] = [
		Vector2(-630, -630),
		Vector2(2430, -630),
		Vector2(-630, 1730),
		Vector2(2430, 1730)
	]

	for corner in corners:
		# Wide soft halo around the floodlight tower.
		draw_circle(corner, 86.0, Color(1.0, 0.96, 0.82, 0.035))
		draw_circle(corner, 62.0, Color(1.0, 0.96, 0.82, 0.055))
		draw_circle(corner, 43.0, Color(0.0, 0.0, 0.0, 0.22))
		draw_circle(corner, 32.0, Color("#16232B"))
		draw_arc(
			corner,
			32.0,
			0.0,
			TAU,
			40,
			Color("#6E8290"),
			4.0
		)

		# Soft lamp glow layers.
		draw_circle(corner, 26.0, Color(1.0, 0.96, 0.82, 0.08))
		draw_circle(corner, 19.0, Color(1.0, 0.96, 0.82, 0.16))
		draw_circle(corner, 12.0, Color(1.0, 0.96, 0.82, 0.38))
		draw_circle(corner, 8.0, Color("#FFF6D8"))
		draw_circle(
			corner + Vector2(-2.5, -2.5),
			3.0,
			Color(1.0, 1.0, 1.0, 0.95)
		)


func draw_floodlight_beams() -> void:
	# Soft light cones sweeping from the four towers toward the centre.
	var corners: Array[Vector2] = [
		Vector2(-630, -630),
		Vector2(2430, -630),
		Vector2(-630, 1730),
		Vector2(2430, 1730)
	]
	var target := Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT / 2.0)
	var near_color := Color(1.0, 0.96, 0.82, 0.060)
	var far_color := Color(1.0, 0.96, 0.82, 0.0)

	for corner in corners:
		var to_center := target - corner
		var beam_direction := to_center.normalized()
		var beam_length := to_center.length() * 0.92
		var beam_side := Vector2(
			-beam_direction.y,
			beam_direction.x
		) * 230.0
		var beam_far := corner + beam_direction * beam_length

		draw_polygon(
			PackedVector2Array([
				corner,
				beam_far + beam_side,
				beam_far - beam_side
			]),
			PackedColorArray([
				near_color,
				far_color,
				far_color
			])
		)

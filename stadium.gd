
extends Node2D

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

const MARGIN := 650.0
const STAND_DEPTH := 400.0
const CROWD_ROWS := 4
const CROWD_SPACING := 85.0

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

const AD_COLORS: Array[Color] = [
	Color("#2475E8"),
	Color("#D94141"),
	Color("#E5B83D"),
	Color("#168C65"),
	Color("#713DB5"),
	Color("#E7E7E7")
]

var stands: Array[Rect2] = []
var crowd_positions: Array[Vector2] = []
var crowd_colors: Array[Color] = []


func _ready() -> void:
	stands = [
		Rect2(0, -650, PITCH_WIDTH, 400),
		Rect2(0, 1350, PITCH_WIDTH, 400),
		Rect2(-650, 0, 400, PITCH_HEIGHT),
		Rect2(2050, 0, 400, PITCH_HEIGHT)
	]

	generate_crowd()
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


func _draw() -> void:
	draw_stadium_floor()
	draw_running_track()

	for rect in stands:
		draw_stand(rect)

	for i in range(crowd_positions.size()):
		draw_circle(crowd_positions[i], 5.0, crowd_colors[i])

	for rect in stands:
		draw_rect(rect, Color("#82919B"), false, 5.0)

	draw_advertising_boards()
	draw_pitch_barriers()
	draw_entrances()
	draw_corner_details()


func draw_stadium_floor() -> void:
	var stadium_rect := Rect2(
		-MARGIN,
		-MARGIN,
		PITCH_WIDTH + MARGIN * 2,
		PITCH_HEIGHT + MARGIN * 2
	)

	draw_rect(stadium_rect, Color("#18232B"))
	draw_rect(stadium_rect, Color("#52616B"), false, 14.0)


func draw_running_track() -> void:
	var outer := Rect2(-230, -230, 2260, 1560)
	var inner := Rect2(-25, -25, 1850, 1150)

	var outer_radius := 200.0
	var inner_radius := 175.0

	# Red track
	draw_colored_polygon(
		rounded_rect_points(outer, outer_radius),
		Color("#A92F35")
	)

	# Inner green area
	draw_colored_polygon(
		rounded_rect_points(inner, inner_radius),
		Color("#267D45")
	)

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
			Color("#F2E8DF"),
			3.0
		)

	# Finish line
	draw_line(
		Vector2(900, -230),
		Vector2(900, -25),
		Color.WHITE,
		4.0
	)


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


func draw_stand(rect: Rect2) -> void:
	draw_rect(rect, Color("#35434D"))

	var horizontal: bool = rect.size.x > rect.size.y

	for i in range(CROWD_ROWS):
		var offset := 20.0 + i * CROWD_SPACING
		var row_rect := rect

		if horizontal:
			row_rect.position.y += offset
			row_rect.size.y = 55.0
		else:
			row_rect.position.x += offset
			row_rect.size.x = 55.0

		draw_rect(row_rect, Color("#465661"))


func draw_advertising_boards() -> void:
	draw_ad_strip(Rect2(0, -255, PITCH_WIDTH, 21), true)
	draw_ad_strip(Rect2(0, 1334, PITCH_WIDTH, 21), true)
	draw_ad_strip(Rect2(-255, 0, 21, PITCH_HEIGHT), false)
	draw_ad_strip(Rect2(2034, 0, 21, PITCH_HEIGHT), false)


func draw_ad_strip(rect: Rect2, horizontal: bool) -> void:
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
		draw_rect(segment, color)

		if horizontal:
			draw_string(
				ThemeDB.fallback_font,
				segment.position + Vector2(8, 15),
				"FOOTBALL",
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				10,
				Color.WHITE
			)


func draw_pitch_barriers() -> void:
	var c := Color("#D9E0E3")

	draw_line(Vector2(-30, -31), Vector2(PITCH_WIDTH + 30, -31), c, 5.0)
	draw_line(Vector2(-30, PITCH_HEIGHT + 31), Vector2(PITCH_WIDTH + 30, PITCH_HEIGHT + 31), c, 5.0)
	draw_line(Vector2(-31, -30), Vector2(-31, PITCH_HEIGHT + 30), c, 5.0)
	draw_line(Vector2(PITCH_WIDTH + 31, -30), Vector2(PITCH_WIDTH + 31, PITCH_HEIGHT + 30), c, 5.0)


func draw_entrances() -> void:
	var c := Color("#101820")

	draw_rect(Rect2(820, -630, 160, 38), c)
	draw_rect(Rect2(820, 1750, 160, 38), c)
	draw_rect(Rect2(-630, 470, 38, 160), c)
	draw_rect(Rect2(2492, 470, 38, 160), c)


func draw_corner_details() -> void:
	var corners: Array[Vector2] = [
		Vector2(-630, -630),
		Vector2(2430, -630),
		Vector2(-630, 1730),
		Vector2(2430, 1730)
	]

	for corner in corners:
		draw_circle(corner, 22.0, Color("#101820"))
		draw_arc(
			corner,
			22.0,
			0.0,
			TAU,
			32,
			Color("#73838D"),
			4.0
		)

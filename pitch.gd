
extends Node2D

# Pitch dimensions
const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

# Colors
const GRASS_COLOR := Color("#267D45")
const STRIPE_COLOR := Color("#FFFFFF12")
const LINE_COLOR := Color.WHITE

# Pitch markings
const LINE_WIDTH := 5.0
const CENTER_RADIUS := 130.0


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	# 1. Grass background
	draw_rect(
		Rect2(0, 0, PITCH_WIDTH, PITCH_HEIGHT),
		GRASS_COLOR
	)

	# 2. Alternating grass stripes
	var stripe_width := PITCH_WIDTH / 10.0

	for i in range(10):
		if i % 2 == 0:
			draw_rect(
				Rect2(
					i * stripe_width,
					0,
					stripe_width,
					PITCH_HEIGHT
				),
				STRIPE_COLOR
			)

	# 3. Outer boundary
	draw_rect(
		Rect2(0, 0, PITCH_WIDTH, PITCH_HEIGHT),
		LINE_COLOR,
		false,
		LINE_WIDTH
	)

	# 4. Halfway line
	draw_line(
		Vector2(PITCH_WIDTH / 2.0, 0),
		Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT),
		LINE_COLOR,
		LINE_WIDTH
	)

	# 5. Center circle
	draw_arc(
		Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT / 2.0),
		CENTER_RADIUS,
		0,
		TAU,
		64,
		LINE_COLOR,
		LINE_WIDTH
	)

	# 6. Center spot
	draw_circle(
		Vector2(PITCH_WIDTH / 2.0, PITCH_HEIGHT / 2.0),
		7.0,
		LINE_COLOR
	)

	# 7. Penalty areas
	var box_width := 180.0
	var box_height := 480.0
	var box_y := (PITCH_HEIGHT - box_height) / 2.0

	draw_rect(
		Rect2(0, box_y, box_width, box_height),
		LINE_COLOR,
		false,
		LINE_WIDTH
	)

	draw_rect(
		Rect2(
			PITCH_WIDTH - box_width,
			box_y,
			box_width,
			box_height
		),
		LINE_COLOR,
		false,
		LINE_WIDTH
	)

	# 8. Goal areas
	var goal_width := 65.0
	var goal_height := 240.0
	var goal_y := (PITCH_HEIGHT - goal_height) / 2.0

	draw_rect(
		Rect2(0, goal_y, goal_width, goal_height),
		LINE_COLOR,
		false,
		LINE_WIDTH
	)

	draw_rect(
		Rect2(
			PITCH_WIDTH - goal_width,
			goal_y,
			goal_width,
			goal_height
		),
		LINE_COLOR,
		false,
		LINE_WIDTH
	)

	# 9. Penalty spots
	draw_circle(
		Vector2(110.0, PITCH_HEIGHT / 2.0),
		6.0,
		LINE_COLOR
	)

	draw_circle(
		Vector2(PITCH_WIDTH - 110.0, PITCH_HEIGHT / 2.0),
		6.0,
		LINE_COLOR
	)


extends CharacterBody2D

@export var movement_speed: float = 200.0

# First-touch ability
@export_range(0.0, 1.0, 0.05)
var first_touch_control: float = 0.75

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#2475E8")
const NUMBER_COLOR := Color.WHITE

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

# Movement
const SPRINT_SPEED := 250.0
const SPRINT_THRESHOLD := 0.95
const DEADZONE := 0.08

# Ball possession
const BALL_TOUCH_DISTANCE := 29.0

# Shooting
const MAX_CHARGE_TIME := 2.0

# Passing
const THROUGH_PASS_DISTANCE := 180.0

@onready var joystick: Control = get_node("../Mobilecontrols/Joystick")
@onready var sprint_button: Control = get_node("../Mobilecontrols/sprintbutton")
@onready var shoot_button: Control = get_node("../Mobilecontrols/shootbutton")
@onready var pass_button: Control = get_node("../Mobilecontrols/passbutton")

@onready var ball: RigidBody2D = get_node("../ball")
@onready var teammate: CharacterBody2D = get_node("../teammate")

var facing_direction := Vector2.RIGHT
var has_possession := false

var previous_shoot_pressed := false

var is_charging_shot := false
var shot_charge := 0.0


func _ready() -> void:
	queue_redraw()


func _physics_process(delta: float) -> void:
	var input_direction: Vector2 = joystick.direction
	var input_strength := minf(input_direction.length(), 1.0)

	var direction := Vector2.ZERO
	var current_speed := 0.0

	# MOVEMENT

	if input_strength > DEADZONE:
		direction = input_direction.normalized()
		facing_direction = direction

		current_speed = movement_speed * sqrt(input_strength)

		if input_strength >= SPRINT_THRESHOLD and sprint_button.is_pressed:
			current_speed = SPRINT_SPEED

	velocity = direction * current_speed

	move_and_slide()

	# Keep player inside pitch

	position.x = clampf(
		position.x,
		PLAYER_RADIUS,
		PITCH_WIDTH - PLAYER_RADIUS
	)

	position.y = clampf(
		position.y,
		PLAYER_RADIUS,
		PITCH_HEIGHT - PLAYER_RADIUS
	)

	# FIRST TOUCH AND POSSESSION

	if not has_possession:
		if not ball.is_possessed:
			var distance := global_position.distance_to(
				ball.global_position
			)

			if distance <= BALL_TOUCH_DISTANCE:
				var touch_direction := facing_direction

				if direction.length_squared() > 0.001:
					touch_direction = direction

				has_possession = ball.receive_ball(
					self,
					touch_direction,
					velocity,
					first_touch_control
				)

	# KEEP BALL IN FRONT

	if has_possession:
		ball.follow_player(
			global_position,
			facing_direction
		)

	# SHOOTING

	handle_shooting(delta)

	# PASSING

	handle_passing()

	queue_redraw()


# SHOOTING

func handle_shooting(delta: float) -> void:
	var shoot_pressed: bool = shoot_button.is_pressed

	# Start charging
	if shoot_pressed and not previous_shoot_pressed:
		if has_possession:
			is_charging_shot = true
			shot_charge = 0.0

	# Charge
	if is_charging_shot and shoot_pressed:
		shot_charge = minf(
			shot_charge + delta,
			MAX_CHARGE_TIME
		)

	# Release shot
	if is_charging_shot and not shoot_pressed:
		if has_possession:
			var power: float = shot_charge / MAX_CHARGE_TIME

			ball.release_ball(
				facing_direction,
				power
			)

			has_possession = false

		is_charging_shot = false
		shot_charge = 0.0

	previous_shoot_pressed = shoot_pressed


# PASSING

func handle_passing() -> void:
	if not pass_button.consume_release():
		return

	if has_possession:
		var power: float = (
			pass_button.charge_time
			/ pass_button.MAX_CHARGE_TIME
		)

		if pass_button.is_through_pass:
			# Through pass

			var target_direction: Vector2 = (
				teammate.global_position - global_position
			).normalized()

			var target_position: Vector2 = (
				teammate.global_position
				+ target_direction * THROUGH_PASS_DISTANCE
			)

			var through_direction: Vector2 = (
				target_position - ball.global_position
			).normalized()

			ball.through_pass(
				through_direction,
				power
			)

		else:
			# Normal pass

			var pass_direction: Vector2 = (
				teammate.global_position - ball.global_position
			).normalized()

			ball.pass_ball(
				pass_direction,
				power
			)

		has_possession = false

	pass_button.reset_gesture()


# PLAYER APPEARANCE

func _draw() -> void:
	# Player shadow
	draw_circle(
		Vector2(2, 3),
		PLAYER_RADIUS,
		Color(0, 0, 0, 0.25)
	)

	# Player body
	draw_circle(
		Vector2.ZERO,
		PLAYER_RADIUS,
		PLAYER_COLOR
	)

	# Player outline
	draw_arc(
		Vector2.ZERO,
		PLAYER_RADIUS,
		0.0,
		TAU,
		48,
		Color.WHITE,
		2.0
	)

	# Player number
	draw_string(
		ThemeDB.fallback_font,
		Vector2(-5, 5),
		"10",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		NUMBER_COLOR
	)

	# Shooting gauge
	if is_charging_shot:
		draw_power_gauge(
			shot_charge / MAX_CHARGE_TIME,
			-PLAYER_RADIUS - 22.0
		)

	# Passing gauge
	if has_possession and pass_button.is_pressed:
		draw_power_gauge(
			pass_button.charge_time / pass_button.MAX_CHARGE_TIME,
			-PLAYER_RADIUS - 38.0
		)


# POWER GAUGE

func draw_power_gauge(
	charge_ratio: float,
	vertical_position: float
) -> void:

	var gauge_width := 64.0
	var gauge_height := 8.0

	charge_ratio = clampf(charge_ratio, 0.0, 1.0)

	var gauge_position := Vector2(
		-gauge_width / 2.0,
		vertical_position
	)

	var gauge_color := Color.GREEN

	if charge_ratio >= 0.7:
		gauge_color = Color.RED
	elif charge_ratio >= 0.4:
		gauge_color = Color.YELLOW

	# Background
	draw_rect(
		Rect2(
			gauge_position,
			Vector2(gauge_width, gauge_height)
		),
		Color("#222222")
	)

	# Power fill
	draw_rect(
		Rect2(
			gauge_position,
			Vector2(gauge_width * charge_ratio, gauge_height)
		),
		gauge_color
	)

	# Outline
	draw_rect(
		Rect2(
			gauge_position,
			Vector2(gauge_width, gauge_height)
		),
		Color.WHITE,
		false,
		1.0
	)

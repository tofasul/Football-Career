
extends CharacterBody2D

@export var movement_speed: float = 200.0
@export_range(0.0, 1.0, 0.05) var first_touch_control: float = 0.75

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#2475E8")
const NUMBER_COLOR := Color.WHITE

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

const SPRINT_SPEED := 250.0
const SPRINT_THRESHOLD := 0.95
const DEADZONE := 0.08

const BALL_TOUCH_DISTANCE := 29.0
const RECEIVE_LOCKOUT := 0.35
const MAX_CHARGE_TIME := 2.0

const TACKLE_DISTANCE := 55.0
const FRONT_SUCCESS_CHANCE := 0.85
const SIDE_SUCCESS_CHANCE := 0.35
const TACKLE_COOLDOWN := 0.8
const FAILED_TACKLE_RECOVERY := 0.6

# SHOT ACCURACY
const MAX_MOVEMENT_ACCURACY_PENALTY := 0.45
const MAX_TURN_ACCURACY_PENALTY := 0.25
const TURN_PENALTY_DECAY := 2.0

@onready var joystick: Control = get_node("../Mobilecontrols/Joystick")
@onready var sprint_button: Control = get_node("../Mobilecontrols/sprintbutton")
@onready var shoot_button: Control = get_node("../Mobilecontrols/shootbutton")
@onready var pass_button: Control = get_node("../Mobilecontrols/passbutton")
@onready var tackle_button: Control = get_node("../Mobilecontrols/tacklebutton")

@onready var ball: RigidBody2D = get_node("../ball")
@onready var teammate: CharacterBody2D = get_node("../teammate")
@onready var opponent: CharacterBody2D = get_node("../opponent")

var facing_direction := Vector2.RIGHT
var has_possession := false

var previous_ball_position := Vector2.ZERO

var previous_shoot_pressed := false
var is_charging_shot := false
var shot_charge := 0.0

var tackle_cooldown := 0.0
var receive_lockout := 0.0

# SHOT ACCURACY STATE
var turn_accuracy_penalty := 0.0


func _ready() -> void:

	previous_ball_position = ball.global_position

	queue_redraw()


func _physics_process(delta: float) -> void:

	has_possession = ball.get("possessor") == self

	tackle_cooldown = maxf(tackle_cooldown - delta, 0.0)
	receive_lockout = maxf(receive_lockout - delta, 0.0)

	# Gradually remove the penalty from an earlier direction change.
	turn_accuracy_penalty = move_toward(
		turn_accuracy_penalty,
		0.0,
		TURN_PENALTY_DECAY * delta
	)

	var input_direction: Vector2 = joystick.direction
	var input_strength := minf(input_direction.length(), 1.0)

	var direction := Vector2.ZERO
	var current_speed := 0.0

	if input_strength > DEADZONE:

		direction = input_direction.normalized()

		# Detect sharp changes in movement direction.
		var turn_angle := absf(
			facing_direction.angle_to(direction)
		)

		var turn_severity := clampf(
			turn_angle / PI,
			0.0,
			1.0
		)

		turn_accuracy_penalty = maxf(
			turn_accuracy_penalty,
			turn_severity * MAX_TURN_ACCURACY_PENALTY
		)

		facing_direction = direction

		current_speed = movement_speed * sqrt(input_strength)

		if input_strength >= SPRINT_THRESHOLD and sprint_button.is_pressed:
			current_speed = SPRINT_SPEED

	velocity = direction * current_speed

	move_and_slide()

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

	# REQUEST LOOSE-BALL POSSESSION.
	if (
		not has_possession
		and not ball.is_possessed
		and receive_lockout <= 0.0
	):

		if is_ball_in_receiving_range():

			var touch_direction := facing_direction

			if direction.length_squared() > 0.001:
				touch_direction = direction

			ball.request_possession(
				self,
				touch_direction,
				velocity,
				first_touch_control,
				BALL_TOUCH_DISTANCE
			)

	if has_possession:

		ball.follow_player(
			global_position,
			facing_direction
		)

	handle_tackling()
	handle_shooting(delta)
	handle_passing()

	previous_ball_position = ball.global_position

	queue_redraw()


# SHOT ACCURACY

func calculate_shot_accuracy() -> float:

	# Faster movement means less control over the shot.
	var movement_ratio := clampf(
		velocity.length() / SPRINT_SPEED,
		0.0,
		1.0
	)

	var movement_penalty := (
		movement_ratio * MAX_MOVEMENT_ACCURACY_PENALTY
	)

	var accuracy := (
		1.0
		- movement_penalty
		- turn_accuracy_penalty
	)

	return clampf(accuracy, 0.35, 1.0)


# SWEPT BALL RECEIVING

func is_ball_in_receiving_range() -> bool:

	var current_ball_position := ball.global_position

	var segment := current_ball_position - previous_ball_position

	if segment.length_squared() < 0.001:

		return global_position.distance_to(
			current_ball_position
		) <= BALL_TOUCH_DISTANCE

	var projection := (
		(global_position - previous_ball_position).dot(segment)
		/ segment.length_squared()
	)

	projection = clampf(projection, 0.0, 1.0)

	var closest_point := previous_ball_position + segment * projection

	return global_position.distance_to(closest_point) <= BALL_TOUCH_DISTANCE


# TACKLING

func handle_tackling() -> void:

	if not tackle_button.consume_tackle():
		return

	if tackle_cooldown > 0.0:
		return

	if has_possession:
		print("TACKLE FAILED: You already have possession.")
		return

	if ball.get("possessor") != opponent:
		print("TACKLE FAILED: Opponent has no possession.")
		tackle_cooldown = FAILED_TACKLE_RECOVERY
		return

	var to_opponent := opponent.global_position - global_position
	var distance := to_opponent.length()

	if distance > TACKLE_DISTANCE:
		print("TACKLE FAILED: Too far away.")
		tackle_cooldown = FAILED_TACKLE_RECOVERY
		return

	if distance < 0.001:
		return

	var target_direction := to_opponent.normalized()
	var facing_dot := facing_direction.normalized().dot(target_direction)

	var success_chance := 0.0

	if facing_dot >= 0.5:
		success_chance = FRONT_SUCCESS_CHANCE

	elif facing_dot >= -0.5:
		success_chance = SIDE_SUCCESS_CHANCE

	else:
		print("TACKLE FAILED: Opponent is behind you.")
		tackle_cooldown = FAILED_TACKLE_RECOVERY
		return

	tackle_cooldown = TACKLE_COOLDOWN

	if randf() > success_chance:
		print("TACKLE FAILED: Opponent resisted.")
		return

	has_possession = ball.transfer_possession(
		self,
		facing_direction,
		velocity,
		first_touch_control
	)

	if has_possession:

		ball.follow_player(
			global_position,
			facing_direction
		)

		print("SUCCESSFUL TACKLE! No. 8 won possession.")


# SHOOTING

func handle_shooting(delta: float) -> void:

	var shoot_pressed: bool = shoot_button.is_pressed

	if shoot_pressed and not previous_shoot_pressed:

		if has_possession:
			is_charging_shot = true
			shot_charge = 0.0

	if is_charging_shot and shoot_pressed:

		shot_charge = minf(
			shot_charge + delta,
			MAX_CHARGE_TIME
		)

	if is_charging_shot and not shoot_pressed:

		if has_possession:

			var power := shot_charge / MAX_CHARGE_TIME
			var accuracy := calculate_shot_accuracy()

			ball.release_ball(
				facing_direction,
				power,
				accuracy
			)

			print("SHOT ACCURACY: ", snappedf(accuracy * 100.0, 0.1), "%")

			has_possession = false
			receive_lockout = RECEIVE_LOCKOUT

		is_charging_shot = false
		shot_charge = 0.0

	previous_shoot_pressed = shoot_pressed


# PASSING

func handle_passing() -> void:

	if not pass_button.consume_release():
		return

	if has_possession:

		var power := clampf(
			pass_button.charge_time / pass_button.MAX_CHARGE_TIME,
			0.0,
			1.0
		)

		if pass_button.is_through_pass:

			ball.through_pass(
				facing_direction,
				power
			)

		else:

			ball.pass_ball(
				facing_direction,
				power
			)

		has_possession = false
		receive_lockout = RECEIVE_LOCKOUT

	pass_button.reset_gesture()


# APPEARANCE

func _draw() -> void:

	draw_circle(
		Vector2(2, 3),
		PLAYER_RADIUS,
		Color(0, 0, 0, 0.25)
	)

	draw_circle(
		Vector2.ZERO,
		PLAYER_RADIUS,
		PLAYER_COLOR
	)

	draw_arc(
		Vector2.ZERO,
		PLAYER_RADIUS,
		0.0,
		TAU,
		48,
		Color.WHITE,
		2.0
	)

	draw_string(
		ThemeDB.fallback_font,
		Vector2(-5, 5),
		"8",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		NUMBER_COLOR
	)

	if is_charging_shot:

		draw_power_gauge(
			shot_charge / MAX_CHARGE_TIME,
			-PLAYER_RADIUS - 22.0
		)

	if has_possession and pass_button.is_pressed:

		draw_power_gauge(
			pass_button.charge_time / pass_button.MAX_CHARGE_TIME,
			-PLAYER_RADIUS - 38.0
		)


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

	draw_rect(
		Rect2(gauge_position, Vector2(gauge_width, gauge_height)),
		Color("#222222")
	)

	draw_rect(
		Rect2(
			gauge_position,
			Vector2(gauge_width * charge_ratio, gauge_height)
		),
		gauge_color
	)

	draw_rect(
		Rect2(gauge_position, Vector2(gauge_width, gauge_height)),
		Color.WHITE,
		false,
		1.0
	)

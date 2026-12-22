
extends CharacterBody2D

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#D93636")
const OUTLINE_COLOR := Color.WHITE
const NUMBER_COLOR := Color.WHITE

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

@export var shirt_number: int = 4
@export var move_speed: float = 145.0
@export var dribble_speed: float = 105.0
@export var ball_receive_distance: float = 29.0

@export var attack_direction: Vector2 = Vector2.LEFT

const FRONT_POSITION_DISTANCE := 55.0
const SIDE_POSITION_DISTANCE := 58.0
const SIDE_ARRIVAL_DISTANCE := 16.0
const POSITION_TOLERANCE := 7.0

const PLAYER_SEPARATION_DISTANCE := 43.0
const TEAMMATE_SEPARATION_DISTANCE := 48.0
const SEPARATION_STRENGTH := 1.4

const TACKLE_DISTANCE := 65.0
const TACKLE_COOLDOWN := 1.0

const MIN_TACKLE_CHANCE := 0.25
const MAX_TACKLE_CHANCE := 0.80
const BEST_TACKLE_DISTANCE := 25.0

const MIN_ANGLE_MULTIPLIER := 0.65
const MAX_ATTACKER_MOVEMENT_PENALTY := 0.15
const MAX_CLOSING_BONUS := 0.05

@onready var ball: RigidBody2D = get_node("../ball")
@onready var player: CharacterBody2D = get_node("../player")
@onready var teammate: CharacterBody2D = get_node("../teammate")

var facing_direction := Vector2.LEFT
var has_possession := false
var tackle_cooldown := 0.0


func _ready() -> void:

	if attack_direction.length_squared() > 0.001:
		facing_direction = attack_direction.normalized()

	queue_redraw()


func _physics_process(delta: float) -> void:

	tackle_cooldown = maxf(
		tackle_cooldown - delta,
		0.0
	)

	if not is_instance_valid(ball):
		velocity = Vector2.ZERO
		move_and_slide()
		return

	has_possession = ball.possessor == self

	if has_possession:
		handle_ball_carrying()

	elif not ball.is_possessed:
		handle_loose_ball()

	elif ball.possessor == player:
		handle_player_defending()

	else:
		handle_pressure()

	move_and_slide()
	_keep_inside_pitch()

	if ball.possessor == self:
		ball.follow_player(
			global_position,
			facing_direction
		)


# LOOSE BALL

func handle_loose_ball() -> void:

	if ball.is_possessed:
		velocity = Vector2.ZERO
		return

	var to_ball := ball.global_position - global_position
	var distance := to_ball.length()

	if distance <= ball_receive_distance:

		velocity = Vector2.ZERO

		ball.request_possession(
			self,
			facing_direction,
			velocity,
			1.0,
			ball_receive_distance
		)

		return

	if distance > 0.001:

		facing_direction = to_ball.normalized()
		velocity = facing_direction * move_speed

	else:
		velocity = Vector2.ZERO


# CARRYING BALL

func handle_ball_carrying() -> void:

	if attack_direction.length_squared() > 0.001:
		facing_direction = attack_direction.normalized()

	velocity = facing_direction * dribble_speed


# DEFEND AGAINST PLAYER

func handle_player_defending() -> void:

	var player_facing: Vector2 = player.get("facing_direction")

	if player_facing.length_squared() < 0.001:
		player_facing = Vector2.RIGHT

	player_facing = player_facing.normalized()

	var to_player := global_position - player.global_position

	var forward_distance := to_player.dot(player_facing)

	var side_direction := player_facing.rotated(PI / 2.0)

	var side_distance := to_player.dot(side_direction)

	var target_position: Vector2

	if forward_distance < 0.0:

		var side_sign := 1.0

		if side_distance < -1.0:
			side_sign = -1.0
		elif absf(side_distance) <= 1.0:
			side_sign = 1.0

		var side_waypoint := (
			player.global_position
			+ side_direction * side_sign * SIDE_POSITION_DISTANCE
		)

		var distance_to_side := global_position.distance_to(
			side_waypoint
		)

		if distance_to_side > SIDE_ARRIVAL_DISTANCE:
			target_position = side_waypoint
		else:
			target_position = (
				player.global_position
				+ player_facing * FRONT_POSITION_DISTANCE
			)

	else:

		target_position = (
			player.global_position
			+ player_facing * FRONT_POSITION_DISTANCE
		)

	var to_target := target_position - global_position
	var target_distance := to_target.length()

	var movement_direction := Vector2.ZERO

	if target_distance > POSITION_TOLERANCE:
		movement_direction = to_target.normalized()

	var player_distance := global_position.distance_to(
		player.global_position
	)

	if player_distance < PLAYER_SEPARATION_DISTANCE:

		var away_from_player := (
			global_position - player.global_position
		).normalized()

		if away_from_player.length_squared() > 0.001:
			movement_direction += away_from_player * SEPARATION_STRENGTH

	if is_instance_valid(teammate):

		var teammate_offset := (
			global_position - teammate.global_position
		)

		var teammate_distance := teammate_offset.length()

		if teammate_distance < TEAMMATE_SEPARATION_DISTANCE:

			if teammate_distance > 0.001:

				var away_from_teammate := teammate_offset.normalized()

				movement_direction += (
					away_from_teammate * SEPARATION_STRENGTH
				)

	if movement_direction.length_squared() > 0.001:

		movement_direction = movement_direction.normalized()
		velocity = movement_direction * move_speed

	else:
		velocity = Vector2.ZERO

	if player_distance > 0.001:
		facing_direction = (
			player.global_position - global_position
		).normalized()

	var current_forward_distance := (
		global_position - player.global_position
	).dot(player_facing)

	if (
		current_forward_distance > 15.0
		and player_distance <= TACKLE_DISTANCE
	):
		try_tackle()


# PRESSURE ON OTHER TEAMMATE

func handle_pressure() -> void:

	var to_ball := ball.global_position - global_position
	var distance := to_ball.length()

	if distance <= 45.0:
		velocity = Vector2.ZERO
		return

	if distance > 0.001:

		facing_direction = to_ball.normalized()
		velocity = facing_direction * move_speed

	else:
		velocity = Vector2.ZERO


# TACKLE SUCCESS CALCULATION

func calculate_tackle_chance(distance: float) -> float:

	var distance_factor := clampf(
		(TACKLE_DISTANCE - distance)
		/ (TACKLE_DISTANCE - BEST_TACKLE_DISTANCE),
		0.0,
		1.0
	)

	var chance := lerpf(
		MIN_TACKLE_CHANCE,
		MAX_TACKLE_CHANCE,
		distance_factor
	)

	var to_opponent := (
		global_position - player.global_position
	).normalized()

	var player_facing: Vector2 = player.get("facing_direction")

	if player_facing.length_squared() < 0.001:
		player_facing = Vector2.RIGHT

	player_facing = player_facing.normalized()

	var angle_alignment := clampf(
		player_facing.dot(to_opponent),
		0.0,
		1.0
	)

	var angle_multiplier := lerpf(
		MIN_ANGLE_MULTIPLIER,
		1.0,
		angle_alignment
	)

	chance *= angle_multiplier

	var attacker_speed: float = player.velocity.length()

	var movement_penalty := clampf(
		attacker_speed / 250.0,
		0.0,
		1.0
	) * MAX_ATTACKER_MOVEMENT_PENALTY

	chance -= movement_penalty

	var closing_direction := (
		player.global_position - global_position
	).normalized()

	var closing_speed := velocity.dot(closing_direction)

	var closing_bonus := clampf(
		closing_speed / move_speed,
		0.0,
		1.0
	) * MAX_CLOSING_BONUS

	chance += closing_bonus

	return clampf(chance, 0.05, MAX_TACKLE_CHANCE)


# TACKLE

func try_tackle() -> void:

	if tackle_cooldown > 0.0:
		return

	if ball.possessor != player:
		return

	var distance := global_position.distance_to(
		player.global_position
	)

	if distance > TACKLE_DISTANCE:
		return

	tackle_cooldown = TACKLE_COOLDOWN

	var success_chance := calculate_tackle_chance(distance)

	if randf() > success_chance:

		print(
			"Opponent failed to tackle. Chance: ",
			roundi(success_chance * 100.0),
			"%"
		)

		return

	has_possession = ball.transfer_possession(
		self,
		facing_direction,
		velocity,
		1.0
	)

	if has_possession:

		ball.follow_player(
			global_position,
			facing_direction
		)

		print("Opponent successfully won the ball!")


# PITCH BOUNDARIES

func _keep_inside_pitch() -> void:

	global_position.x = clampf(
		global_position.x,
		PLAYER_RADIUS,
		PITCH_WIDTH - PLAYER_RADIUS
	)

	global_position.y = clampf(
		global_position.y,
		PLAYER_RADIUS,
		PITCH_HEIGHT - PLAYER_RADIUS
	)


# APPEARANCE

func _draw() -> void:

	draw_circle(
		Vector2(2.0, 3.0),
		PLAYER_RADIUS,
		Color(0.0, 0.0, 0.0, 0.25)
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
		OUTLINE_COLOR,
		2.0
	)

	draw_string(
		ThemeDB.fallback_font,
		Vector2(-5.0, 5.0),
		str(shirt_number),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		14,
		NUMBER_COLOR
	)

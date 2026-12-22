
extends CharacterBody2D

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#2475E8")
const NUMBER_COLOR := Color.WHITE

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

const BALL_RECEIVE_DISTANCE := 29.0

const MOVEMENT_SPEED := 150.0
const SPACE_MOVEMENT_TIME := 1.5
const SPACE_ARRIVAL_DISTANCE := 12.0
const SPACE_RADIUS := 130.0

const WAIT_BEFORE_PASS := 0.8
const PASS_CHARGE_TIME := 1.0
const AI_PASS_POWER := 0.55
const RETURN_WAIT_TIME := 0.5

const MAX_PASS_DISTANCE := 600.0
const PASS_LANE_BLOCK_DISTANCE := 65.0

const SPACE_DIRECTIONS := [
	Vector2.RIGHT,
	Vector2.LEFT,
	Vector2.UP,
	Vector2.DOWN,
	Vector2(1.0, 1.0),
	Vector2(1.0, -1.0),
	Vector2(-1.0, 1.0),
	Vector2(-1.0, -1.0)
]

@export var shirt_number: int = 10
@export_range(0.0, 1.0, 0.05) var first_touch_control: float = 0.75

enum AI_STATE {
	WAITING,
	ASSESSING_SITUATION,
	MOVING_TO_SPACE,
	CHARGING_PASS,
	WAITING_FOR_RETURN
}

@onready var ball: RigidBody2D = get_node("../ball")
@onready var controlled_player: CharacterBody2D = get_node("../player")
@onready var opponent: CharacterBody2D = get_node("../opponent")

var has_possession := false
var ai_state := AI_STATE.WAITING

var state_timer := 0.0
var charge_timer := 0.0

var facing_direction := Vector2.LEFT
var movement_direction := Vector2.ZERO
var space_target := Vector2.ZERO

var previous_ball_position := Vector2.ZERO

var waiting_for_player_receive := false
var return_pass_expected := false


func _ready() -> void:

	previous_ball_position = ball.global_position

	if not ball.is_possessed:
		has_possession = ball.acquire_possession(self)

	if has_possession:
		ball.follow_player(global_position, facing_direction)

	state_timer = WAIT_BEFORE_PASS

	queue_redraw()


func _physics_process(delta: float) -> void:

	if not is_instance_valid(controlled_player):
		return

	has_possession = ball.get("possessor") == self

	var to_player := controlled_player.global_position - global_position

	if to_player.length_squared() > 0.001:
		facing_direction = to_player.normalized()

	# DETECT NO. 8 RECEIVING OUR PASS
	if waiting_for_player_receive and controlled_player.has_possession:

		waiting_for_player_receive = false
		return_pass_expected = true

	# RECEIVE NO. 8'S RETURN PASS
	if (
		return_pass_expected
		and not has_possession
		and not ball.is_possessed
		and not controlled_player.has_possession
	):

		if is_ball_in_receiving_range():

			var touch_direction := get_open_space_direction()

			has_possession = ball.receive_ball(
				self,
				touch_direction,
				velocity,
				first_touch_control
			)

			if has_possession:

				return_pass_expected = false
				waiting_for_player_receive = false

				velocity = Vector2.ZERO
				state_timer = RETURN_WAIT_TIME
				charge_timer = 0.0

				ai_state = AI_STATE.WAITING_FOR_RETURN

	# GENERAL LOOSE-BALL HANDLING
	# Do not chase our own pass while waiting for No. 8.
	if not ball.is_possessed and not waiting_for_player_receive:

		handle_loose_ball(delta)

		if has_possession:

			return_pass_expected = false
			waiting_for_player_receive = false

			ai_state = AI_STATE.WAITING
			state_timer = WAIT_BEFORE_PASS
			charge_timer = 0.0

		previous_ball_position = ball.global_position
		queue_redraw()
		return

	# NORMAL AI STATES
	match ai_state:

		AI_STATE.WAITING:
			handle_waiting(delta)

		AI_STATE.ASSESSING_SITUATION:
			handle_assessing_situation(delta)

		AI_STATE.MOVING_TO_SPACE:
			handle_moving_to_space(delta)

		AI_STATE.CHARGING_PASS:
			handle_charging_pass(delta)

		AI_STATE.WAITING_FOR_RETURN:
			handle_waiting_for_return(delta)

	# KEEP BALL WITH NO. 10
	if has_possession:

		ball.follow_player(
			global_position,
			facing_direction
		)

	previous_ball_position = ball.global_position

	queue_redraw()


# LOOSE-BALL HANDLING
func handle_loose_ball(delta: float) -> void:

	var to_ball := ball.global_position - global_position
	var distance := to_ball.length()

	if distance <= BALL_RECEIVE_DISTANCE:

		velocity = Vector2.ZERO

		if ball.acquire_possession(self):
			has_possession = true

		return

	if distance > 0.001:

		facing_direction = to_ball.normalized()
		velocity = facing_direction * MOVEMENT_SPEED

	else:

		velocity = Vector2.ZERO

	move_and_slide()

	_keep_inside_pitch()


# PITCH BOUNDARIES
func _keep_inside_pitch() -> void:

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


# SWEPT BALL RECEIVING
func is_ball_in_receiving_range() -> bool:

	var current_ball_position := ball.global_position
	var segment := current_ball_position - previous_ball_position

	if segment.length_squared() < 0.001:

		return global_position.distance_to(
			current_ball_position
		) <= BALL_RECEIVE_DISTANCE

	var projection := (
		(global_position - previous_ball_position).dot(segment)
		/ segment.length_squared()
	)

	projection = clampf(projection, 0.0, 1.0)

	var closest_point := previous_ball_position + segment * projection

	return global_position.distance_to(
		closest_point
	) <= BALL_RECEIVE_DISTANCE


# FIND OPEN SPACE DIRECTION
func get_open_space_direction() -> Vector2:

	var best_direction := facing_direction
	var best_score := -INF

	for direction in SPACE_DIRECTIONS:

		var candidate: Vector2 = (
			global_position
			+ direction.normalized() * SPACE_RADIUS
		)

		candidate.x = clampf(
			candidate.x,
			PLAYER_RADIUS,
			PITCH_WIDTH - PLAYER_RADIUS
		)

		candidate.y = clampf(
			candidate.y,
			PLAYER_RADIUS,
			PITCH_HEIGHT - PLAYER_RADIUS
		)

		var opponent_distance := candidate.distance_to(
			opponent.global_position
		)

		if opponent_distance > best_score:

			best_score = opponent_distance
			best_direction = direction.normalized()

	return best_direction


# WAITING
func handle_waiting(delta: float) -> void:

	velocity = Vector2.ZERO

	if not has_possession:
		return

	state_timer -= delta

	if state_timer <= 0.0:

		ai_state = AI_STATE.ASSESSING_SITUATION
		state_timer = 0.35


# ASSESS PASSING LANE
func handle_assessing_situation(delta: float) -> void:

	velocity = Vector2.ZERO

	if not has_possession:
		return

	state_timer -= delta

	if state_timer > 0.0:
		return

	if is_pass_lane_clear():

		start_charging_pass()

	else:

		start_moving_to_space()


# CHECK PASSING LANE FROM A POSITION
func is_pass_lane_clear_from(start: Vector2) -> bool:

	var finish := controlled_player.global_position
	var segment := finish - start

	if segment.length() > MAX_PASS_DISTANCE:
		return false

	if segment.length_squared() < 0.001:
		return false

	var projection := (
		(opponent.global_position - start).dot(segment)
		/ segment.length_squared()
	)

	if projection < 0.0 or projection > 1.0:
		return true

	var closest_point := start + segment * projection

	var opponent_distance := opponent.global_position.distance_to(
		closest_point
	)

	return opponent_distance > PASS_LANE_BLOCK_DISTANCE


func is_pass_lane_clear() -> bool:

	return is_pass_lane_clear_from(global_position)


# FIND NEARBY SPACE
func find_nearby_space() -> Vector2:

	var best_position := global_position
	var best_score := -INF

	for direction in SPACE_DIRECTIONS:

		var candidate: Vector2 = (
			global_position
			+ direction.normalized() * SPACE_RADIUS
		)

		candidate.x = clampf(
			candidate.x,
			PLAYER_RADIUS,
			PITCH_WIDTH - PLAYER_RADIUS
		)

		candidate.y = clampf(
			candidate.y,
			PLAYER_RADIUS,
			PITCH_HEIGHT - PLAYER_RADIUS
		)

		var distance_from_opponent := candidate.distance_to(
			opponent.global_position
		)

		var distance_moved := global_position.distance_to(
			candidate
		)

		var lane_clear := is_pass_lane_clear_from(candidate)

		var score := distance_from_opponent - distance_moved * 0.6

		if lane_clear:
			score += 500.0

		if score > best_score:

			best_score = score
			best_position = candidate

	return best_position


# MOVE INTO NEARBY SPACE
func start_moving_to_space() -> void:

	space_target = find_nearby_space()

	var to_target := space_target - global_position

	if to_target.length_squared() > 0.001:
		movement_direction = to_target.normalized()
	else:
		movement_direction = Vector2.ZERO

	ai_state = AI_STATE.MOVING_TO_SPACE
	state_timer = SPACE_MOVEMENT_TIME


func handle_moving_to_space(delta: float) -> void:

	if not has_possession:

		velocity = Vector2.ZERO
		return

	var to_target := space_target - global_position
	var distance := to_target.length()

	# SPECIAL CASE:
	# After moving to escape pressure, pass immediately
	# when the new passing lane is clear.
	if distance <= SPACE_ARRIVAL_DISTANCE:

		velocity = Vector2.ZERO

		if is_pass_lane_clear():

			start_charging_pass()

		else:

			ai_state = AI_STATE.ASSESSING_SITUATION
			state_timer = 0.0

		return

	if distance > 0.001:
		movement_direction = to_target.normalized()

	velocity = movement_direction * MOVEMENT_SPEED

	move_and_slide()

	_keep_inside_pitch()

	state_timer -= delta

	if state_timer <= 0.0:

		velocity = Vector2.ZERO
		ai_state = AI_STATE.ASSESSING_SITUATION
		state_timer = 0.0


# START PASSING
func start_charging_pass() -> void:

	velocity = Vector2.ZERO
	charge_timer = 0.0

	ai_state = AI_STATE.CHARGING_PASS


# CHARGE PASS
func handle_charging_pass(delta: float) -> void:

	if not has_possession:
		return

	if not is_pass_lane_clear():

		charge_timer = 0.0
		start_moving_to_space()
		return

	charge_timer += delta

	if charge_timer >= PASS_CHARGE_TIME:
		make_pass()


# PASS TO NO. 8
func make_pass() -> void:

	if not has_possession:
		return

	if not is_pass_lane_clear():

		charge_timer = 0.0
		start_moving_to_space()
		return

	var pass_direction := (
		controlled_player.global_position - ball.global_position
	).normalized()

	if pass_direction.length_squared() < 0.001:
		return

	ball.pass_ball(
		pass_direction,
		AI_PASS_POWER
	)

	has_possession = false

	waiting_for_player_receive = true
	return_pass_expected = false

	velocity = Vector2.ZERO
	charge_timer = 0.0

	ai_state = AI_STATE.WAITING_FOR_RETURN


# WAIT FOR NO. 8 TO RETURN THE BALL
func handle_waiting_for_return(delta: float) -> void:

	velocity = Vector2.ZERO

	if not has_possession:
		return

	state_timer -= delta

	if state_timer <= 0.0:

		ai_state = AI_STATE.ASSESSING_SITUATION
		state_timer = 0.0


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
		str(shirt_number),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		NUMBER_COLOR
	)

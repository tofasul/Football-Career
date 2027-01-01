
extends CharacterBody2D

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#2475E8")
const NUMBER_COLOR := Color.WHITE

const BALL_RECEIVE_DISTANCE := 29.0

# AI passing
const WAIT_BEFORE_PASS := 0.8
const PASS_CHARGE_TIME := 1.0
const AI_PASS_POWER := 0.55
const RETURN_WAIT_TIME := 0.5

enum AI_STATE {
	WAITING,
	CHARGING,
	WAITING_FOR_RECEIVE,
	WAITING_FOR_RETURN
}

@export var shirt_number: int = 8

@onready var ball: RigidBody2D = get_node("../ball")

var controlled_player: CharacterBody2D

var has_possession := false

var ai_state := AI_STATE.WAITING

var state_timer := 0.0
var charge_timer := 0.0

var facing_direction := Vector2.LEFT


func _ready() -> void:
	# Find the controlled player among our siblings
	for child in get_parent().get_children():
		if child is CharacterBody2D and child != self:
			controlled_player = child
			break

	if controlled_player == null:
		push_error("Teammate AI: Controlled player not found.")
		return

	# Start with possession for passing practice
	if not ball.is_possessed:
		has_possession = ball.acquire_possession(self)

	if has_possession:
		ball.follow_player(
			global_position,
			facing_direction
		)

	state_timer = WAIT_BEFORE_PASS

	queue_redraw()


func _physics_process(delta: float) -> void:
	if controlled_player == null:
		return

	# Always face the controlled player
	var to_player := (
		controlled_player.global_position
		- global_position
	)

	if to_player.length_squared() > 0.001:
		facing_direction = to_player.normalized()

	# Keep ball in front when possessing it
	if has_possession:
		ball.follow_player(
			global_position,
			facing_direction
		)

	# AI STATE MACHINE
	match ai_state:

		AI_STATE.WAITING:
			handle_waiting(delta)

		AI_STATE.CHARGING:
			handle_charging(delta)

		AI_STATE.WAITING_FOR_RECEIVE:
			handle_waiting_for_receive(delta)

		AI_STATE.WAITING_FOR_RETURN:
			handle_waiting_for_return(delta)

	queue_redraw()


# WAIT BEFORE PASSING

func handle_waiting(delta: float) -> void:
	if not has_possession:
		return

	state_timer -= delta

	if state_timer <= 0.0:
		charge_timer = 0.0
		ai_state = AI_STATE.CHARGING


# CHARGE AND PASS

func handle_charging(delta: float) -> void:
	if not has_possession:
		return

	charge_timer += delta

	if charge_timer >= PASS_CHARGE_TIME:
		make_pass()


# MAKE PASS

func make_pass() -> void:
	if not has_possession:
		return

	var pass_direction := (
		controlled_player.global_position
		- ball.global_position
	).normalized()

	ball.pass_ball(
		pass_direction,
		AI_PASS_POWER
	)

	has_possession = false

	ai_state = AI_STATE.WAITING_FOR_RECEIVE


# WAIT UNTIL PLAYER RECEIVES THE BALL

func handle_waiting_for_receive(_delta: float) -> void:
	if not ball.is_possessed:
		return

	var distance := ball.global_position.distance_to(
		controlled_player.global_position
	)

	if distance <= 60.0:
		state_timer = RETURN_WAIT_TIME
		ai_state = AI_STATE.WAITING_FOR_RETURN


# WAIT FOR BALL TO RETURN TO TEAMMATE

func handle_waiting_for_return(delta: float) -> void:
	state_timer -= delta

	if state_timer > 0.0:
		return

	if ball.is_possessed:
		return

	var distance := global_position.distance_to(
		ball.global_position
	)

	if distance <= BALL_RECEIVE_DISTANCE:
		has_possession = ball.acquire_possession(self)

		if has_possession:
			charge_timer = 0.0
			state_timer = WAIT_BEFORE_PASS
			ai_state = AI_STATE.WAITING


# APPEARANCE

func _draw() -> void:
	# Shadow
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

	# Outline
	draw_arc(
		Vector2.ZERO,
		PLAYER_RADIUS,
		0.0,
		TAU,
		48,
		Color.WHITE,
		2.0
	)

	# Shirt number
	draw_string(
		ThemeDB.fallback_font,
		Vector2(-5, 5),
		str(shirt_number),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		NUMBER_COLOR
	)

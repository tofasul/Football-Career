
extends RigidBody2D

const BALL_RADIUS := 9.0
const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0
const DRIBBLE_DISTANCE := 27.0

const FIRST_TOUCH_SETTLE_SPEED := 100.0
const MAX_FIRST_TOUCH_DISTANCE := 36.0

const MIN_SHOT_SPEED := 220.0
const MAX_SHOT_SPEED := 900.0
const MIN_NORMAL_PASS_SPEED := 250.0
const MAX_NORMAL_PASS_SPEED := 600.0
const MIN_THROUGH_PASS_SPEED := 350.0
const MAX_THROUGH_PASS_SPEED := 750.0

# SHOT ACCURACY
const MIN_SHOT_DEVIATION := 0.5
const MAX_SHOT_DEVIATION := 14.0

# CONTESTED BALL
const RECOVERY_APPROACH_BONUS := 12.0
const RECOVERY_TIE_MARGIN := 2.0

var is_possessed := false
var possessor: Node2D = null
var first_touch_offset := Vector2.ZERO

var original_collision_layer: int
var original_collision_mask: int

var recovery_requests: Array[Dictionary] = []


func _ready() -> void:
	gravity_scale = 0.0
	mass = 0.45
	linear_damp = 2.2
	angular_damp = 2.0
	lock_rotation = true

	original_collision_layer = collision_layer
	original_collision_mask = collision_mask

	contact_monitor = true
	max_contacts_reported = 4

	queue_redraw()


func _physics_process(delta: float) -> void:

	resolve_recovery_requests()

	if is_possessed and first_touch_offset.length_squared() > 0.01:
		first_touch_offset = first_touch_offset.move_toward(
			Vector2.ZERO,
			FIRST_TOUCH_SETTLE_SPEED * delta
		)


# CENTRALIZED LOOSE-BALL RECOVERY

func request_possession(
	requesting_player: Node2D,
	direction: Vector2,
	player_velocity: Vector2,
	control_quality: float,
	max_distance: float = 29.0
) -> void:

	if is_possessed or not is_instance_valid(requesting_player):
		return

	var distance := requesting_player.global_position.distance_to(
		global_position
	)

	if distance > max_distance:
		return

	for request in recovery_requests:
		if request["player"] == requesting_player:
			request["direction"] = direction
			request["velocity"] = player_velocity
			request["quality"] = control_quality
			request["max_distance"] = max_distance
			return

	recovery_requests.append({
		"player": requesting_player,
		"direction": direction,
		"velocity": player_velocity,
		"quality": control_quality,
		"max_distance": max_distance
	})


func resolve_recovery_requests() -> void:

	if is_possessed:
		recovery_requests.clear()
		return

	var valid_requests: Array[Dictionary] = []

	for request in recovery_requests:

		var requesting_player: Node2D = request["player"]

		if not is_instance_valid(requesting_player):
			continue

		var distance := requesting_player.global_position.distance_to(
			global_position
		)

		if distance > float(request["max_distance"]):
			continue

		valid_requests.append(request)

	recovery_requests.clear()

	if valid_requests.is_empty():
		return

	var best_score := INF
	var best_requests: Array[Dictionary] = []

	for request in valid_requests:

		var requesting_player: Node2D = request["player"]

		var to_ball := (
			global_position - requesting_player.global_position
		)

		var distance := to_ball.length()
		var approach_bonus := 0.0

		var player_velocity: Vector2 = request["velocity"]

		if distance > 0.001 and player_velocity.length_squared() > 0.001:

			var movement_alignment := player_velocity.normalized().dot(
				to_ball.normalized()
			)

			approach_bonus = (
				maxf(movement_alignment, 0.0)
				* RECOVERY_APPROACH_BONUS
			)

		var score := distance - approach_bonus

		if score < best_score - RECOVERY_TIE_MARGIN:

			best_score = score
			best_requests.clear()
			best_requests.append(request)

		elif absf(score - best_score) <= RECOVERY_TIE_MARGIN:

			best_requests.append(request)

	var winner_index := randi_range(
		0,
		best_requests.size() - 1
	)

	var winner: Dictionary = best_requests[winner_index]

	var winner_player: Node2D = winner["player"]

	if is_possessed:
		return

	receive_ball(
		winner_player,
		winner["direction"],
		winner["velocity"],
		winner["quality"]
	)


# POSSESSION

func acquire_possession(_player: Node2D) -> bool:
	return receive_ball(
		_player,
		Vector2.RIGHT,
		Vector2.ZERO,
		1.0
	)


func transfer_possession(
	new_owner: Node2D,
	direction: Vector2 = Vector2.RIGHT,
	owner_velocity: Vector2 = Vector2.ZERO,
	control_quality: float = 1.0
) -> bool:

	if new_owner == null:
		return false

	if possessor == new_owner and is_possessed:
		return true

	if is_possessed:
		prepare_release()

	recovery_requests.clear()

	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0

	return receive_ball(
		new_owner,
		direction,
		owner_velocity,
		control_quality
	)


# RECEIVING

func receive_ball(
	_player: Node2D,
	movement_direction: Vector2,
	player_velocity: Vector2,
	control_quality: float
) -> bool:

	if is_possessed or _player == null:
		return false

	var incoming_velocity: Vector2 = linear_velocity
	var incoming_speed: float = incoming_velocity.length()

	var touch_direction := movement_direction.normalized()

	if touch_direction.length_squared() < 0.001:
		touch_direction = Vector2.RIGHT

	if incoming_speed > 100.0:

		var incoming_direction := incoming_velocity.normalized()

		var incoming_influence := clampf(
			incoming_speed / 3000.0,
			0.0,
			0.20
		)

		touch_direction = touch_direction.lerp(
			incoming_direction,
			incoming_influence
		).normalized()

	var quality := clampf(control_quality, 0.0, 1.0)

	var incoming_touch := clampf(
		(incoming_speed - 180.0) * 0.05,
		0.0,
		28.0
	)

	var movement_bonus := clampf(
		player_velocity.length() / 250.0,
		0.0,
		1.0
	) * 5.0

	var touch_distance := (
		incoming_touch * (1.2 - quality * 0.65)
		+ movement_bonus
	)

	touch_distance = clampf(
		touch_distance,
		0.0,
		MAX_FIRST_TOUCH_DISTANCE
	)

	first_touch_offset = touch_direction * touch_distance

	is_possessed = true
	possessor = _player

	_player.set("has_possession", true)

	collision_layer = 0
	collision_mask = 0

	freeze = true
	sleeping = false

	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0

	recovery_requests.clear()

	return true


# DRIBBLING

func follow_player(
	player_position: Vector2,
	direction: Vector2
) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	var offset := safe_direction * DRIBBLE_DISTANCE

	global_position = (
		player_position
		+ offset
		+ first_touch_offset
	)


# RELEASE BALL

func prepare_release(direction: Vector2 = Vector2.ZERO) -> void:

	if is_instance_valid(possessor):

		possessor.set("has_possession", false)

		if direction.length_squared() > 0.001:

			global_position = (
				possessor.global_position
				+ direction.normalized() * (
					17.0 + BALL_RADIUS + 3.0
				)
			)

	is_possessed = false
	possessor = null

	first_touch_offset = Vector2.ZERO
	recovery_requests.clear()

	collision_layer = original_collision_layer
	collision_mask = original_collision_mask

	freeze = false
	sleeping = false


# SHOOTING WITH ACCURACY

func release_ball(
	direction: Vector2,
	power: float,
	accuracy: float = 1.0
) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	prepare_release(safe_direction)

	var shot_power := clampf(power, 0.0, 1.0)

	var shot_speed := lerpf(
		MIN_SHOT_SPEED,
		MAX_SHOT_SPEED,
		shot_power
	)

	# Lower accuracy produces a wider possible angle deviation.
	var safe_accuracy := clampf(accuracy, 0.0, 1.0)

	var deviation_degrees := lerpf(
		MAX_SHOT_DEVIATION,
		MIN_SHOT_DEVIATION,
		safe_accuracy
	)

	var deviation_radians := deg_to_rad(deviation_degrees)

	var random_deviation := randf_range(
		-deviation_radians,
		deviation_radians
	)

	safe_direction = safe_direction.rotated(random_deviation)

	linear_velocity = safe_direction * shot_speed


# NORMAL PASS

func pass_ball(direction: Vector2, power: float) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	prepare_release(safe_direction)

	var pass_power := clampf(power, 0.0, 1.0)

	var pass_speed := lerpf(
		MIN_NORMAL_PASS_SPEED,
		MAX_NORMAL_PASS_SPEED,
		pass_power
	)

	linear_velocity = safe_direction * pass_speed


# THROUGH PASS

func through_pass(direction: Vector2, power: float) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	prepare_release(safe_direction)

	var pass_power := clampf(power, 0.0, 1.0)

	var pass_speed := lerpf(
		MIN_THROUGH_PASS_SPEED,
		MAX_THROUGH_PASS_SPEED,
		pass_power
	)

	linear_velocity = safe_direction * pass_speed


# BALL BOUNDARIES

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:

	if is_possessed:
		return

	var ball_position := state.transform.origin

	ball_position.x = clampf(
		ball_position.x,
		BALL_RADIUS,
		PITCH_WIDTH - BALL_RADIUS
	)

	ball_position.y = clampf(
		ball_position.y,
		BALL_RADIUS,
		PITCH_HEIGHT - BALL_RADIUS
	)

	state.transform = Transform2D(
		state.transform.get_rotation(),
		ball_position
	)


# APPEARANCE

func _draw() -> void:

	draw_circle(Vector2(2, 3), BALL_RADIUS, Color(0, 0, 0, 0.25))
	draw_circle(Vector2.ZERO, BALL_RADIUS, Color.WHITE)
	draw_circle(Vector2.ZERO, 3.0, Color.BLACK)

	draw_arc(
		Vector2.ZERO,
		BALL_RADIUS,
		0.0,
		TAU,
		32,
		Color.BLACK,
		1.2
	)

	draw_circle(Vector2(0, -5), 1.8, Color.BLACK)
	draw_circle(Vector2(5, 0), 1.8, Color.BLACK)
	draw_circle(Vector2(-5, 0), 1.8, Color.BLACK)
	draw_circle(Vector2(0, 5), 1.8, Color.BLACK)

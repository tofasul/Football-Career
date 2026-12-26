
extends RigidBody2D

const BALL_RADIUS := 9.0
const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0
const DRIBBLE_DISTANCE := 27.0

const FIRST_TOUCH_SETTLE_SPEED := 100.0
const MAX_FIRST_TOUCH_DISTANCE := 55.0

# DIRECTIONAL FIRST TOUCH
const MIN_TOUCH_INCOMING_SPEED := 140.0
const MAX_TOUCH_INCOMING_SPEED := 1000.0
const MAX_TOUCH_FROM_INCOMING := 30.0
const MAX_TOUCH_FROM_MOVEMENT := 24.0
const STANDING_TRAP_CUSHION := 0.65
const BAD_CONTROL_TOUCH_MULTIPLIER := 0.9
const INCOMING_INFLUENCE_SPEED := 2000.0
const MAX_INCOMING_DIRECTION_INFLUENCE := 0.35
const MAX_INCOMING_INFLUENCE_REDUCTION := 0.6
const HEAD_ON_TOUCH_PENALTY := 0.35
const STRIDE_TOUCH_REDUCTION := 0.25

const MIN_SHOT_SPEED := 220.0
const MAX_SHOT_SPEED := 900.0
const MIN_NORMAL_PASS_SPEED := 250.0
const MAX_NORMAL_PASS_SPEED := 600.0
const MIN_THROUGH_PASS_SPEED := 350.0
const MAX_THROUGH_PASS_SPEED := 750.0

# AI PASS POWER
const PASS_RELEASE_DISTANCE := 29.0
const PASS_TRAVEL_MARGIN := 1.15
const PASS_ARRIVAL_BUFFER := 15.0
const MAX_AI_PASS_SPEED := 760.0

# LEAD PASSING (aim where the receiver will be)
const RECEIVER_PITCH_MARGIN := 17.0
const MAX_PASS_LEAD_TIME := 1.2
const LEAD_PASS_ITERATIONS := 3

# SETTLING & LOOSE BALLS
const BALL_SETTLE_SPEED := 12.0
const BOUNDARY_BOUNCE := 0.35

# SHOT ACCURACY
const MIN_SHOT_DEVIATION := 0.5
const MAX_SHOT_DEVIATION := 14.0

# PASS ACCURACY
const MIN_PASS_DEVIATION := 0.6
const MAX_PASS_DEVIATION := 18.0

# LOFTED PASSING (ball height above the pitch)
const GROUND_LINEAR_DAMP := 1.1
const AIR_LINEAR_DAMP := 0.55
const LOFTED_GRAVITY := 700.0
const MIN_LOFT_FLIGHT_TIME := 0.65
const MAX_LOFT_FLIGHT_TIME := 1.30
const MIN_LOFT_LAND_DISTANCE := 120.0
const MAX_LOFT_LAND_DISTANCE := 520.0
const MIN_LOFTED_PASS_SPEED := 150.0
const MAX_LOFTED_PASS_SPEED := 700.0
const BALL_CONTROL_HEIGHT := 28.0
const LANDING_BOUNCE := 0.35
const LANDING_BOUNCE_MIN_SPEED := 150.0
const LANDING_BOUNCE_FRICTION := 0.82
const HEIGHT_VISUAL_SCALE := 0.5

# CONTESTED BALL
const RECOVERY_APPROACH_BONUS := 12.0
const RECOVERY_TIE_MARGIN := 2.0

# INTERCEPTION
const INTERCEPT_REACH := 36.0
const INTERCEPT_BASE_CHANCE := 0.55
const MIN_INTERCEPT_CHANCE := 0.05
const MAX_INTERCEPT_CHANCE := 0.90
const INTERCEPT_SPEED_MIN := 200.0
const INTERCEPT_SPEED_MAX := 700.0
const MAX_INTERCEPT_SPEED_PENALTY := 0.40
const MAX_INTERCEPT_DISTANCE_PENALTY := 0.30
const MAX_INTERCEPT_MOVEMENT_BONUS := 0.20
const THROUGH_PASS_INTERCEPT_PENALTY := 0.22
const DEFLECTION_SPEED_FACTOR := 0.40
const DEFLECTION_MAX_TURN_DEGREES := 25.0
const INTERCEPT_RETRY_COOLDOWN := 0.4
const INTERCEPT_LOOKAHEAD_DISTANCE := 280.0
# A pass slower than this is no longer "in flight": it is a loose ball.
const PASS_INTERCEPT_MIN_SPEED := 120.0

var is_possessed := false
var possessor: Node2D = null
var first_touch_offset := Vector2.ZERO
var height := 0.0
var vertical_velocity := 0.0

var original_collision_layer: int
var original_collision_mask: int

var recovery_requests: Array[Dictionary] = []

# PASS IN FLIGHT STATE (used by the interception system)
var pass_in_flight := false
var pass_passer: Node2D = null
var pass_receiver: Node2D = null
var pass_type := ""
var pass_launch_speed := 0.0
var pass_start_position := Vector2.ZERO
var pass_direction := Vector2.RIGHT

var previous_ball_position := Vector2.ZERO


func _ready() -> void:

	# Resolve loose-ball requests AFTER every player has submitted theirs.
	process_physics_priority = 10

	previous_ball_position = global_position

	gravity_scale = 0.0
	mass = 0.45
	linear_damp = GROUND_LINEAR_DAMP
	angular_damp = 2.0
	lock_rotation = true

	original_collision_layer = collision_layer
	original_collision_mask = collision_mask

	contact_monitor = true
	max_contacts_reported = 4

	queue_redraw()


func _physics_process(delta: float) -> void:

	if height > 0.0 or vertical_velocity > 0.0:
		update_ball_height(delta)

	# Interceptions must be checked BEFORE loose-ball requests, so a
	# defender in the passing lane gets his attempt first.
	update_interceptions()

	resolve_recovery_requests()

	if is_possessed and first_touch_offset.length_squared() > 0.01:

		first_touch_offset = first_touch_offset.move_toward(
			Vector2.ZERO,
			FIRST_TOUCH_SETTLE_SPEED * delta
		)

	previous_ball_position = global_position


# BALL HEIGHT (LOFTED BALLS)

func is_ball_airborne() -> bool:

	return height > BALL_CONTROL_HEIGHT


func update_ball_height(delta: float) -> void:

	vertical_velocity -= LOFTED_GRAVITY * delta
	height += vertical_velocity * delta

	if height <= 0.0:
		land_ball(absf(vertical_velocity))

	queue_redraw()


func land_ball(impact_speed: float) -> void:

	height = 0.0
	linear_damp = GROUND_LINEAR_DAMP

	# The ball is back in play: players can collide with and control it.
	collision_layer = original_collision_layer
	collision_mask = original_collision_mask

	var horizontal_speed := linear_velocity.length()

	if (
		impact_speed > LANDING_BOUNCE_MIN_SPEED
		and horizontal_speed > 40.0
	):

		vertical_velocity = impact_speed * LANDING_BOUNCE
		linear_velocity *= LANDING_BOUNCE_FRICTION

	else:

		vertical_velocity = 0.0


# SWEPT RECEIVING RANGE

func is_position_in_receiving_range(
	point: Vector2,
	max_distance: float
) -> bool:

	var segment := global_position - previous_ball_position

	if segment.length_squared() < 0.001:

		return point.distance_to(global_position) <= max_distance

	var projection := (
		(point - previous_ball_position).dot(segment)
		/ segment.length_squared()
	)

	projection = clampf(projection, 0.0, 1.0)

	var closest_point := previous_ball_position + segment * projection

	return point.distance_to(closest_point) <= max_distance


# CENTRALIZED LOOSE-BALL RECOVERY

func request_possession(
	requesting_player: Node2D,
	direction: Vector2,
	player_velocity: Vector2,
	control_quality: float,
	max_distance: float = 29.0
) -> void:

	if (
		is_possessed
		or is_ball_airborne()
		or not is_instance_valid(requesting_player)
	):
		return

	if not is_position_in_receiving_range(
		requesting_player.global_position,
		max_distance
	):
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

		if not is_position_in_receiving_range(
			requesting_player.global_position,
			float(request["max_distance"])
		):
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


# PASS IN FLIGHT TRACKING

func start_pass_tracking(
	passer: Node2D,
	direction: Vector2,
	new_pass_type: String,
	receiver: Node2D = null
) -> void:

	pass_in_flight = true
	pass_passer = passer
	pass_receiver = receiver

	if pass_receiver == null:
		pass_receiver = infer_pass_receiver(passer)

	pass_type = new_pass_type
	pass_launch_speed = linear_velocity.length()
	pass_start_position = global_position

	# The ball was placed at the passer's feet when the pass started, so
	# start the swept-range check fresh from the release point.
	previous_ball_position = global_position

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	pass_direction = safe_direction


func clear_pass_in_flight() -> void:

	pass_in_flight = false
	pass_passer = null
	pass_receiver = null
	pass_type = ""
	pass_launch_speed = 0.0
	pass_start_position = Vector2.ZERO
	pass_direction = Vector2.RIGHT


func infer_pass_receiver(passer: Node2D) -> Node2D:

	if passer == null:
		return null

	# Blue team: No. 8 and No. 10 pass to each other.
	if passer.name == "player":
		var mate_node: Node = get_node_or_null("../teammate")
		if mate_node is Node2D:
			return mate_node as Node2D
		return null

	if passer.name == "teammate":
		var player_node_blue: Node = get_node_or_null("../player")
		if player_node_blue is Node2D:
			return player_node_blue as Node2D
		return null

	# Red team: the pass goes to the OTHER red player,
	# whatever the nodes are called.
	for red in get_red_defenders():
		if red != passer:
			return red

	return null


# Find EVERY red opponent, whatever its node name is.
func get_red_defenders() -> Array[CharacterBody2D]:

	var defenders: Array[CharacterBody2D] = []
	var parent_node: Node = get_parent()

	if parent_node == null:
		return defenders

	for sibling in parent_node.get_children():

		if not (sibling is CharacterBody2D):
			continue

		if is_red_player_node(sibling):
			defenders.append(sibling as CharacterBody2D)

	return defenders


func is_red_player_node(node: Node) -> bool:

	if not (node is CharacterBody2D):
		return false

	if node.has_method("try_tackle"):
		return true

	var node_script: Script = node.get_script()

	if node_script == null:
		return false

	return node_script.resource_path.to_lower().contains("opponent")


func get_player_label(player_node: Node2D) -> String:

	if player_node == null:
		return "Unknown"

	if player_node.name == "player":
		return "No. 8"

	if player_node.name == "teammate":
		return "No. 10"

	# Red players: show the shirt number from the red player script
	# (Red #4 / Red #5), not the node name.
	var shirt_value = player_node.get("shirt_number")

	if shirt_value != null and int(shirt_value) > 0:
		return "Red #" + str(int(shirt_value))

	if player_node.name == "opponent":
		return "Red #4"

	if player_node.name == "opponent_teammate":
		return "Red #5"

	return str(player_node.name)


# A pass is interceptable only while it is on the ground and was not
# lofted over the defenders.
func is_pass_interceptable() -> bool:

	return (
		pass_in_flight
		and not is_possessed
		and not is_ball_airborne()
		and pass_type != "LOFTED"
	)


# True while the ball is still on its way from a pass this player just
# played. Used by the AI so a passer does not chase his own pass.
func is_own_pass_traveling(passer: Node2D) -> bool:

	if not pass_in_flight or pass_passer != passer:
		return false

	if pass_type == "LOFTED":
		return height > 0.0

	return linear_velocity.length() >= PASS_INTERCEPT_MIN_SPEED


# Where on the pass line the defender should run to cut the pass out.
func get_intercept_point(defender_position: Vector2) -> Vector2:

	var speed := linear_velocity.length()

	if speed < 1.0:
		return clamp_to_pitch(global_position)

	var direction := linear_velocity / speed
	var to_defender := defender_position - global_position
	var ahead := to_defender.dot(direction)

	if ahead <= 0.0:
		return clamp_to_pitch(global_position)

	# The ball cannot roll further than speed / damp, so never aim past
	# the point where it will stop.
	var remaining_roll := speed / get_total_linear_damp()
	var lookahead := minf(ahead, remaining_roll)
	lookahead = minf(lookahead, INTERCEPT_LOOKAHEAD_DISTANCE)

	return clamp_to_pitch(global_position + direction * lookahead)


# Where a loose rolling ball will be after a player runs toward it for
# a short moment. Used by No. 8's interception lunge.
func get_loose_ball_target(
	from_position: Vector2,
	chase_speed: float,
	max_time: float
) -> Vector2:

	if is_possessed:
		return clamp_to_pitch(global_position)

	var speed := linear_velocity.length()

	if speed < 1.0:
		return clamp_to_pitch(global_position)

	var direction := linear_velocity / speed
	var distance := from_position.distance_to(global_position)
	var travel_time := clampf(
		distance / maxf(chase_speed, 1.0),
		0.0,
		max_time
	)

	var total_damp := get_total_linear_damp()
	var ball_travel := (
		speed * (1.0 - exp(-total_damp * travel_time)) / total_damp
	)

	return clamp_to_pitch(global_position + direction * ball_travel)


# INTERCEPTION ATTEMPTS

func update_interceptions() -> void:

	if not pass_in_flight:
		return

	if is_possessed:
		clear_pass_in_flight()
		return

	# Lofted passes fly over everyone. Once the ball lands it is a
	# normal loose ball and anyone can chase it.
	if pass_type == "LOFTED" or is_ball_airborne():
		return

	if linear_velocity.length() < PASS_INTERCEPT_MIN_SPEED:
		clear_pass_in_flight()
		return

	for defender in get_red_defenders():

		if defender == pass_passer or defender == pass_receiver:
			continue

		var defender_cooldown: float = defender.get("intercept_cooldown")

		if defender_cooldown > 0.0:
			continue

		if not is_position_in_receiving_range(
			defender.global_position,
			INTERCEPT_REACH
		):
			continue

		resolve_interception_attempt(defender)
		return


func resolve_interception_attempt(defender: CharacterBody2D) -> void:

	var ball_speed := linear_velocity.length()
	var travel_direction := linear_velocity / maxf(ball_speed, 0.001)

	var to_defender := defender.global_position - global_position

	# Perpendicular distance from the defender to the ball's path.
	var distance_to_line := absf(
		travel_direction.cross(to_defender)
	)

	# Judge the pass by the speed it was struck with. A fast pass that
	# has slowed down on the way is still a hard pass to cut out.
	var penalty_speed := maxf(pass_launch_speed, ball_speed)

	var speed_ratio := clampf(
		(penalty_speed - INTERCEPT_SPEED_MIN)
		/ maxf(INTERCEPT_SPEED_MAX - INTERCEPT_SPEED_MIN, 1.0),
		0.0,
		1.0
	)

	var speed_penalty := speed_ratio * MAX_INTERCEPT_SPEED_PENALTY

	var distance_ratio := clampf(
		distance_to_line / INTERCEPT_REACH,
		0.0,
		1.0
	)

	var distance_penalty := distance_ratio * MAX_INTERCEPT_DISTANCE_PENALTY

	# Stepping into the pass helps.
	var movement_bonus := 0.0
	var defender_velocity := defender.velocity

	if (
		defender_velocity.length() > 1.0
		and to_defender.length_squared() > 0.001
	):

		var toward_ball := -to_defender.normalized()

		var alignment := maxf(
			defender_velocity.normalized().dot(toward_ball),
			0.0
		)

		var speed_factor := clampf(
			defender_velocity.length() / 100.0,
			0.0,
			1.0
		)

		movement_bonus = (
			alignment * speed_factor * MAX_INTERCEPT_MOVEMENT_BONUS
		)

	var type_penalty := 0.0

	if pass_type == "THROUGH":
		type_penalty = THROUGH_PASS_INTERCEPT_PENALTY

	var success_chance := (
		INTERCEPT_BASE_CHANCE
		- speed_penalty
		- distance_penalty
		+ movement_bonus
		- type_penalty
	)

	success_chance = clampf(
		success_chance,
		MIN_INTERCEPT_CHANCE,
		MAX_INTERCEPT_CHANCE
	)

	print("--- INTERCEPTION ATTEMPT ---")
	print("Defender: ", get_player_label(defender))
	print("Pass type: ", pass_type)
	print("Ball speed: ", snappedf(ball_speed, 0.1))
	print("Pass launch speed: ", snappedf(pass_launch_speed, 0.1))
	print("Distance to pass line: ", snappedf(distance_to_line, 0.1), " px")
	print("Movement bonus: ", snappedf(movement_bonus * 100.0, 0.1), "%")
	print("Speed penalty: ", snappedf(speed_penalty * 100.0, 0.1), "%")
	print("Distance penalty: ", snappedf(distance_penalty * 100.0, 0.1), "%")
	print("Pass-type penalty: ", snappedf(type_penalty * 100.0, 0.1), "%")
	print("Success chance: ", snappedf(success_chance * 100.0, 0.1), "%")

	# A loose-ball request from the same frame must not steal the result
	# (especially after a deflection).
	recovery_requests.clear()

	if randf() <= success_chance:

		var control_direction := Vector2.LEFT
		var attack: Vector2 = defender.get("attack_direction")

		if attack.length_squared() > 0.001:
			control_direction = attack.normalized()
		else:
			var facing: Vector2 = defender.get("facing_direction")

			if facing.length_squared() > 0.001:
				control_direction = facing.normalized()

		var won: bool = receive_ball(
			defender,
			control_direction,
			defender.velocity,
			1.0
		)

		clear_pass_in_flight()

		print("Result: CLEAN INTERCEPTION")

		if won:
			print(get_player_label(defender), " takes the ball.")

		return

	# Failed interception: the ball deflects off the defender.
	# It loses 60% of its speed and turns up to 25 degrees, so it becomes
	# a 50/50 loose ball.
	var deflection_degrees := randf_range(
		-DEFLECTION_MAX_TURN_DEGREES,
		DEFLECTION_MAX_TURN_DEGREES
	)

	var deflected_direction := travel_direction.rotated(
		deg_to_rad(deflection_degrees)
	)

	var deflected_speed := ball_speed * DEFLECTION_SPEED_FACTOR

	linear_velocity = deflected_direction * deflected_speed

	clear_pass_in_flight()

	defender.set("intercept_cooldown", INTERCEPT_RETRY_COOLDOWN)

	print("Deflection angle: ", snappedf(deflection_degrees, 0.1), " degrees")
	print("Deflected speed: ", snappedf(deflected_speed, 0.1))
	print("Result: DEFLECTED")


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

	# The pass is over: it reached a player.
	clear_pass_in_flight()

	# A ball that reaches a player is back on the ground.
	height = 0.0
	vertical_velocity = 0.0
	linear_damp = GROUND_LINEAR_DAMP

	var incoming_velocity: Vector2 = linear_velocity
	var incoming_speed: float = incoming_velocity.length()

	var incoming_direction := Vector2.ZERO

	if incoming_speed > 0.1:
		incoming_direction = incoming_velocity / incoming_speed

	var safe_quality := clampf(control_quality, 0.0, 1.0)

	# Where the player wants to take the ball (stick / AI space direction).
	var steer_direction := movement_direction.normalized()

	if steer_direction.length_squared() < 0.001:
		steer_direction = Vector2.RIGHT

	# 0 = standing still, 1 = running at full sprint speed.
	var player_speed := player_velocity.length()
	var steer_factor := clampf(player_speed / 250.0, 0.0, 1.0)

	# 1) TOUCH DIRECTION.
	# If the ball is rolling fast, it drags the touch toward its own
	# direction. Better control and active steering both reduce that.
	var touch_direction := steer_direction

	if incoming_speed > 0.1:

		var incoming_influence := clampf(
			incoming_speed / INCOMING_INFLUENCE_SPEED,
			0.0,
			MAX_INCOMING_DIRECTION_INFLUENCE
		)

		incoming_influence *= (
			1.0 - safe_quality * MAX_INCOMING_INFLUENCE_REDUCTION
		)

		incoming_influence *= lerpf(1.0, 0.5, steer_factor)

		touch_direction = steer_direction.lerp(
			incoming_direction,
			incoming_influence
		).normalized()

	# 2) TOUCH WEIGHT.
	# Fast incoming ball = heavier touch; poor control = heavier touch.
	var incoming_pressure := clampf(
		(incoming_speed - MIN_TOUCH_INCOMING_SPEED)
		/ (MAX_TOUCH_INCOMING_SPEED - MIN_TOUCH_INCOMING_SPEED),
		0.0,
		1.0
	)

	var quality_factor := (
		1.0 + (1.0 - safe_quality) * BAD_CONTROL_TOUCH_MULTIPLIER
	)

	# Cushion the ball when standing still (a tight trap).
	var trap_factor := lerpf(STANDING_TRAP_CUSHION, 1.0, steer_factor)

	var incoming_touch := (
		incoming_pressure
		* MAX_TOUCH_FROM_INCOMING
		* quality_factor
		* trap_factor
	)

	# Pushing the stick gives a directional touch into space.
	# Standing still gives no push, so the ball is trapped tight.
	var steer_touch := (
		steer_factor
		* MAX_TOUCH_FROM_MOVEMENT
		* (0.6 + 0.4 * safe_quality)
	)

	var touch_distance := incoming_touch + steer_touch

	# Running with the pass (in stride) is clean.
	# Running straight into the pass knocks the ball away heavier.
	if incoming_speed > 0.1 and steer_factor > 0.0:

		var head_on := maxf(-steer_direction.dot(incoming_direction), 0.0)
		var stride := maxf(steer_direction.dot(incoming_direction), 0.0)

		touch_distance *= 1.0 + head_on * HEAD_ON_TOUCH_PENALTY * steer_factor
		touch_distance *= 1.0 - stride * STRIDE_TOUCH_REDUCTION * steer_factor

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
				+ direction.normalized() * PASS_RELEASE_DISTANCE
			)

	is_possessed = false
	possessor = null

	first_touch_offset = Vector2.ZERO
	recovery_requests.clear()
	clear_pass_in_flight()

	height = 0.0
	vertical_velocity = 0.0
	linear_damp = GROUND_LINEAR_DAMP

	collision_layer = original_collision_layer
	collision_mask = original_collision_mask

	freeze = false
	sleeping = false


# SHOOTING WITH ACCURACY DEBUG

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

	var actual_deviation := rad_to_deg(random_deviation)

	safe_direction = safe_direction.rotated(random_deviation)

	print("--- BALL SHOT DEBUG ---")
	print("Shot power: ", snappedf(shot_power * 100.0, 0.1), "%")
	print("Shot speed: ", snappedf(shot_speed, 0.1))
	print("Accuracy received: ", snappedf(safe_accuracy * 100.0, 0.1), "%")
	print("Maximum possible deviation: ", snappedf(deviation_degrees, 0.01), " degrees")
	print("Actual random deviation: ", snappedf(actual_deviation, 0.01), " degrees")

	linear_velocity = safe_direction * shot_speed


# PASSING

func get_total_linear_damp() -> float:

	return (
		linear_damp
		+ float(ProjectSettings.get_setting(
			"physics/2d/default_linear_damp",
			0.1
		))
	)


# Pick a pass speed that lets the ball roll from the passer into the
# receiver's range, no matter how far apart they are.
func get_pass_speed_for_distance(
	passer_position: Vector2,
	target_position: Vector2,
	receiver_range: float = 29.0
) -> float:

	var distance := passer_position.distance_to(target_position)

	var travel_needed := maxf(
		distance - PASS_RELEASE_DISTANCE - receiver_range,
		0.0
	)

	# A rolling ball with linear damping covers about speed / damp px
	# in total, so invert that to find the speed we need.
	var required_speed := (
		travel_needed * PASS_TRAVEL_MARGIN + PASS_ARRIVAL_BUFFER
	) * get_total_linear_damp()

	return clampf(
		required_speed,
		MIN_NORMAL_PASS_SPEED,
		MAX_AI_PASS_SPEED
	)


# How long the ball takes to roll a given distance at a given speed.
func get_pass_travel_time(distance: float, speed: float) -> float:

	if distance <= 0.0:
		return 0.0

	var total_damp := get_total_linear_damp()
	var safe_speed := maxf(speed, 1.0)

	# Fraction of the ball's total roll distance that this pass needs.
	var roll_fraction := clampf(
		distance * total_damp / safe_speed,
		0.0,
		0.95
	)

	var travel_time := -log(1.0 - roll_fraction) / total_damp

	return clampf(travel_time, 0.0, MAX_PASS_LEAD_TIME)


func clamp_to_pitch(point: Vector2) -> Vector2:

	return Vector2(
		clampf(
			point.x,
			RECEIVER_PITCH_MARGIN,
			PITCH_WIDTH - RECEIVER_PITCH_MARGIN
		),
		clampf(
			point.y,
			RECEIVER_PITCH_MARGIN,
			PITCH_HEIGHT - RECEIVER_PITCH_MARGIN
		)
	)


# Predict where the receiver will be when the pass reaches them,
# using their current speed and the time the ball needs to arrive.
func get_lead_pass_target(
	passer_position: Vector2,
	target_position: Vector2,
	target_velocity: Vector2,
	receiver_range: float = 29.0
) -> Vector2:

	if target_velocity.length() < 5.0:
		return target_position

	var predicted_position := target_position

	for _iteration in range(LEAD_PASS_ITERATIONS):

		var pass_speed := get_pass_speed_for_distance(
			passer_position,
			predicted_position,
			receiver_range
		)

		var distance_to_cover := maxf(
			passer_position.distance_to(predicted_position)
			- PASS_RELEASE_DISTANCE
			- receiver_range,
			0.0
		)

		var travel_time := get_pass_travel_time(
			distance_to_cover,
			pass_speed
		)

		predicted_position = clamp_to_pitch(
			target_position + target_velocity * travel_time
		)

	return predicted_position


# LOFTED PASS HELPERS

func get_lofted_landing_distance(power: float) -> float:

	return lerpf(
		MIN_LOFT_LAND_DISTANCE,
		MAX_LOFT_LAND_DISTANCE,
		clampf(power, 0.0, 1.0)
	)


func get_lofted_power_for_distance(distance: float) -> float:

	return clampf(
		(distance - MIN_LOFT_LAND_DISTANCE)
		/ maxf(MAX_LOFT_LAND_DISTANCE - MIN_LOFT_LAND_DISTANCE, 1.0),
		0.0,
		1.0
	)


func get_lofted_flight_time(power: float) -> float:

	return lerpf(
		MIN_LOFT_FLIGHT_TIME,
		MAX_LOFT_FLIGHT_TIME,
		clampf(power, 0.0, 1.0)
	)


# Where a receiver will be when a lofted pass comes back down.
func get_lofted_pass_target(
	target_position: Vector2,
	target_velocity: Vector2,
	power: float
) -> Vector2:

	if target_velocity.length() < 5.0:
		return clamp_to_pitch(target_position)

	var flight_time := get_lofted_flight_time(power)

	return clamp_to_pitch(
		target_position + target_velocity * flight_time
	)


# Where a ball that is in the air will come back down. Uses the same
# gravity and air drag as the real flight, so the receiver can run onto it.
func get_lofted_landing_position() -> Vector2:

	if height <= 0.0:
		return clamp_to_pitch(global_position)

	var gravity: float = LOFTED_GRAVITY
	var landing_time: float = (
		vertical_velocity
		+ sqrt(
			maxf(
				vertical_velocity * vertical_velocity
				+ 2.0 * gravity * height,
				0.0
			)
		)
	) / gravity

	landing_time = clampf(
		landing_time,
		0.0,
		MAX_LOFT_FLIGHT_TIME * 1.2
	)

	var air_damp: float = get_total_linear_damp()

	if air_damp <= 0.001:
		return clamp_to_pitch(
			global_position + linear_velocity * landing_time
		)

	var distance_factor: float = (
		1.0 - exp(-air_damp * landing_time)
	) / air_damp

	return clamp_to_pitch(
		global_position + linear_velocity * distance_factor
	)


func pass_ball_at_speed(
	direction: Vector2,
	speed: float,
	receiver: Node2D = null,
	new_pass_type: String = "NORMAL"
) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	var passer: Node2D = possessor

	prepare_release(safe_direction)

	linear_velocity = safe_direction * clampf(
		speed,
		MIN_NORMAL_PASS_SPEED,
		MAX_AI_PASS_SPEED
	)

	# Remember who kicked it, who it is meant for and what kind of pass
	# it is, so defenders in the lane can try to intercept it.
	start_pass_tracking(
		passer,
		safe_direction,
		new_pass_type,
		receiver
	)


# PLAYER PASS WITH ACCURACY (random deviation from 0..1 accuracy)

func release_player_pass(
	direction: Vector2,
	pass_speed: float,
	accuracy: float,
	new_pass_type: String
) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	var safe_accuracy := clampf(accuracy, 0.0, 1.0)

	var deviation_degrees := lerpf(
		MAX_PASS_DEVIATION,
		MIN_PASS_DEVIATION,
		safe_accuracy
	)

	var deviation_radians := deg_to_rad(deviation_degrees)

	var random_deviation := randf_range(
		-deviation_radians,
		deviation_radians
	)

	var actual_deviation := rad_to_deg(random_deviation)

	safe_direction = safe_direction.rotated(random_deviation)

	print("--- BALL PASS DEBUG (", new_pass_type, ") ---")
	print("Pass speed: ", snappedf(pass_speed, 0.1))
	print("Accuracy received: ", snappedf(safe_accuracy * 100.0, 0.1), "%")
	print("Maximum possible deviation: ", snappedf(deviation_degrees, 0.01), " degrees")
	print("Actual random deviation: ", snappedf(actual_deviation, 0.01), " degrees")

	pass_ball_at_speed(safe_direction, pass_speed, null, new_pass_type)


# NORMAL PASS (power 0..1 from the player's pass button)

func pass_ball(
	direction: Vector2,
	power: float,
	accuracy: float = 1.0
) -> void:

	if not is_possessed:
		return

	var pass_power := clampf(power, 0.0, 1.0)

	var pass_speed := lerpf(
		MIN_NORMAL_PASS_SPEED,
		MAX_NORMAL_PASS_SPEED,
		pass_power
	)

	release_player_pass(
		direction,
		pass_speed,
		accuracy,
		"NORMAL"
	)


# THROUGH PASS (power 0..1; accuracy 0..1)

func through_pass(
	direction: Vector2,
	power: float,
	accuracy: float = 1.0
) -> void:

	if not is_possessed:
		return

	var pass_power := clampf(power, 0.0, 1.0)

	var pass_speed := lerpf(
		MIN_THROUGH_PASS_SPEED,
		MAX_THROUGH_PASS_SPEED,
		pass_power
	)

	release_player_pass(
		direction,
		pass_speed,
		accuracy,
		"THROUGH"
	)


# LOFTED PASS (chip over opponents; power 0..1, accuracy 0..1)
# landing_distance > 0: the ball comes down that far from the passer
# (used by AI passes aimed at a specific spot).
# landing_distance <= 0: the hold power picks the landing distance.

func lofted_pass(
	direction: Vector2,
	power: float,
	accuracy: float = 1.0,
	landing_distance: float = 0.0,
	receiver: Node2D = null
) -> void:

	if not is_possessed:
		return

	var safe_direction := direction.normalized()

	if safe_direction.length_squared() < 0.001:
		safe_direction = Vector2.RIGHT

	var pass_power := clampf(power, 0.0, 1.0)

	var flight_time := get_lofted_flight_time(pass_power)

	var safe_accuracy := clampf(accuracy, 0.0, 1.0)

	var deviation_degrees := lerpf(
		MAX_PASS_DEVIATION,
		MIN_PASS_DEVIATION,
		safe_accuracy
	)

	var deviation_radians := deg_to_rad(deviation_degrees)

	var random_deviation := randf_range(
		-deviation_radians,
		deviation_radians
	)

	var actual_deviation := rad_to_deg(random_deviation)

	safe_direction = safe_direction.rotated(random_deviation)

	var passer: Node2D = possessor

	prepare_release(safe_direction)

	# Take off: the ball rises, flies with little air drag and passes
	# over players until it drops below BALL_CONTROL_HEIGHT.
	height = 1.0
	vertical_velocity = 0.5 * LOFTED_GRAVITY * flight_time
	linear_damp = AIR_LINEAR_DAMP

	collision_layer = 0
	collision_mask = 0

	var target_distance := landing_distance

	if target_distance <= 0.0:

		target_distance = get_lofted_landing_distance(pass_power)

	var travel_distance := maxf(
		target_distance - PASS_RELEASE_DISTANCE,
		1.0
	)

	# A ball with linear damping covers
	# speed * (1 - e^(-damp * time)) / damp in that time.
	var air_damp := get_total_linear_damp()

	var speed_factor := (
		1.0 - exp(-air_damp * flight_time)
	) / air_damp

	var horizontal_speed := clampf(
		travel_distance / speed_factor,
		MIN_LOFTED_PASS_SPEED,
		MAX_LOFTED_PASS_SPEED
	)

	linear_velocity = safe_direction * horizontal_speed

	# Lofted passes are tracked as passes, but they cannot be intercepted
	# while they are in the air.
	start_pass_tracking(passer, safe_direction, "LOFTED", receiver)

	print("--- BALL LOFTED PASS DEBUG ---")
	print("Hold power: ", snappedf(pass_power * 100.0, 0.1), "%")
	print("Flight time: ", snappedf(flight_time, 0.01), " s")
	print("Horizontal speed: ", snappedf(horizontal_speed, 0.1))
	print("Vertical speed: ", snappedf(vertical_velocity, 0.1))
	print("Accuracy received: ", snappedf(safe_accuracy * 100.0, 0.1), "%")
	print("Maximum possible deviation: ", snappedf(deviation_degrees, 0.01), " degrees")
	print("Actual random deviation: ", snappedf(actual_deviation, 0.01), " degrees")
	print("Landing distance: ", snappedf(target_distance, 0.1))

	queue_redraw()


# AI PASS (normal, through or lofted) TO A TARGET POINT

func ai_pass_to_point(
	target_point: Vector2,
	new_pass_type: String,
	receiver: Node2D = null
) -> bool:

	if not is_possessed:
		return false

	var target_position := clamp_to_pitch(target_point)
	var to_target := target_position - global_position
	var distance := to_target.length()

	if distance < 1.0:
		return false

	var direction := to_target / distance

	if new_pass_type == "LOFTED":

		if distance < MIN_LOFT_LAND_DISTANCE * 0.6:
			return false

		var loft_power := get_lofted_power_for_distance(distance)
		lofted_pass(direction, loft_power, 1.0, distance, receiver)
		return true

	var pass_speed := get_pass_speed_for_distance(
		global_position,
		target_position,
		PASS_RELEASE_DISTANCE
	)

	if new_pass_type == "THROUGH":
		pass_speed = maxf(pass_speed, MIN_THROUGH_PASS_SPEED)

	pass_ball_at_speed(
		direction,
		pass_speed,
		receiver,
		new_pass_type
	)

	return true


# BALL BOUNDARIES

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:

	if is_possessed:
		return

	var ball_position := state.transform.origin
	var ball_velocity := state.linear_velocity

	# Soft bounce off the pitch edges instead of pinning the ball
	# against the wall.
	if ball_position.x < BALL_RADIUS:

		ball_position.x = BALL_RADIUS

		if ball_velocity.x < 0.0:
			ball_velocity.x = -ball_velocity.x * BOUNDARY_BOUNCE

	elif ball_position.x > PITCH_WIDTH - BALL_RADIUS:

		ball_position.x = PITCH_WIDTH - BALL_RADIUS

		if ball_velocity.x > 0.0:
			ball_velocity.x = -ball_velocity.x * BOUNDARY_BOUNCE

	if ball_position.y < BALL_RADIUS:

		ball_position.y = BALL_RADIUS

		if ball_velocity.y < 0.0:
			ball_velocity.y = -ball_velocity.y * BOUNDARY_BOUNCE

	elif ball_position.y > PITCH_HEIGHT - BALL_RADIUS:

		ball_position.y = PITCH_HEIGHT - BALL_RADIUS

		if ball_velocity.y > 0.0:
			ball_velocity.y = -ball_velocity.y * BOUNDARY_BOUNCE

	# A loose ball that has slowed down enough comes to a complete stop
	# instead of creeping forever.
	if height <= 0.0 and ball_velocity.length() < BALL_SETTLE_SPEED:
		ball_velocity = Vector2.ZERO
		state.angular_velocity = 0.0
		clear_pass_in_flight()

	state.linear_velocity = ball_velocity

	state.transform = Transform2D(
		state.transform.get_rotation(),
		ball_position
	)


# APPEARANCE

func _draw() -> void:

	# The shadow stays on the pitch; the ball is drawn higher and a
	# little smaller the further it is off the ground.
	var height_ratio := height / 120.0
	var visual_scale := clampf(1.0 - height_ratio * 0.25, 0.7, 1.0)
	var lift := height * HEIGHT_VISUAL_SCALE

	draw_circle(
		Vector2(2, 3),
		BALL_RADIUS * visual_scale,
		Color(0, 0, 0, 0.25 * visual_scale)
	)

	if lift > 0.01:

		draw_set_transform(
			Vector2(0, -lift),
			0.0,
			Vector2(visual_scale, visual_scale)
		)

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
	draw_circle(Vector2(5, 0) * -1.0, 1.8, Color.BLACK)
	draw_circle(Vector2(0, 5), 1.8, Color.BLACK)

	if lift > 0.01:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

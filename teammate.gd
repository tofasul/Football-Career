extends CharacterBody2D

const PLAYER_VISUAL = preload("res://scenes/players/player_visual.gd")

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#2475E8")
const PLAYER_ACCENT_COLOR := Color("#93C5FD")

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0
const PITCH_MARGIN := 45.0

const BALL_RECEIVE_DISTANCE := 29.0
const ARRIVAL_TOLERANCE := 12.0

const MOVE_SPEED := 165.0
const DRIBBLE_SPEED := 140.0

const SPACE_RADIUS := 130.0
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

# ON-BALL
const PASS_DECISION_INTERVAL := 0.20
const PASS_WINDUP_TIME := 0.18
const MAX_PASS_DISTANCE := 600.0
const THROUGH_PASS_AHEAD_DISTANCE := 85.0
const THROUGH_RUN_SPEED := 60.0
const THROUGH_MIN_SPACE := 45.0
const PASS_LANE_BLOCK_DISTANCE := 65.0
const PRESSURE_RADIUS := 80.0
const FINAL_THIRD_X := 1380.0
const DRIBBLE_GOAL_POINT := Vector2(1580.0, 550.0)
const DRIBBLE_TARGET_X := 1580.0
const DRIBBLE_CUTBACK_X := 1420.0
const AVOID_RADIUS := 95.0
const AVOID_WEIGHT := 1.6

const MIN_LOFT_DISTANCE := 120.0
const MAX_LOFT_LAND_DISTANCE := 520.0
const RECEIVER_MARKED_DISTANCE := 55.0
const LOFT_LANDING_MIN_OPEN := 32.0
const LOFT_LANDING_GOOD_OPEN := 75.0

# OFF-BALL SUPPORT
const SUPPORT_RETARGET_TIME := 0.45
const SUPPORT_MIN_DISTANCE := 120.0
const SUPPORT_MAX_DISTANCE := 440.0
const SUPPORT_LANE_BLOCK_DISTANCE := 55.0
const SUPPORT_MIN_OPEN_DISTANCE := 65.0
const SUPPORT_ANGLES := [-80.0, -55.0, -30.0, 0.0, 30.0, 55.0, 80.0]
const SUPPORT_DISTANCES := [150.0, 220.0, 300.0, 380.0]

enum AI_STATE {
	OFF_BALL_SUPPORT,
	DRIBBLING,
	PASS_WINDUP
}

@export var shirt_number: int = 10
@export_range(0.0, 1.0, 0.05) var first_touch_control: float = 0.75

@onready var ball: RigidBody2D = get_node("../ball")
@onready var controlled_player: CharacterBody2D = get_node("../player")

var has_possession := false
var ai_state := AI_STATE.OFF_BALL_SUPPORT

var facing_direction := Vector2.RIGHT
var movement_direction := Vector2.ZERO
var previous_ball_position := Vector2.ZERO

var support_target := Vector2.ZERO
var support_timer := 0.0

var decision_timer := 0.0
var pass_windup_timer := 0.0
var chosen_pass_type := ""
var dribble_cutting_back := false


func _ready() -> void:

	# Safety net: No. 10 keeps number 10 even if the scene export is empty.
	if shirt_number <= 0:
		shirt_number = 10

	if first_touch_control <= 0.0:
		first_touch_control = 0.75

	previous_ball_position = ball.global_position

	if not bool(ball.get("is_possessed")):
		has_possession = bool(ball.acquire_possession(self))

	if has_possession:
		ball.follow_player(global_position, facing_direction)

	queue_redraw()


func _physics_process(delta: float) -> void:

	if not is_instance_valid(controlled_player):
		return

	var had_possession := has_possession
	has_possession = ball.get("possessor") == self

	# WE JUST WON THE BALL: START DRIBBLING.
	if has_possession and not had_possession:

		ai_state = AI_STATE.DRIBBLING
		decision_timer = 0.15
		pass_windup_timer = 0.0
		support_timer = 0.0
		chosen_pass_type = ""
		dribble_cutting_back = false

	# WE JUST LOST THE BALL: STOP ANY WIND-UP AND MOVE OFF THE BALL.
	elif not has_possession and had_possession:

		ai_state = AI_STATE.OFF_BALL_SUPPORT
		pass_windup_timer = 0.0
		support_timer = 0.0
		chosen_pass_type = ""

	var own_pass_traveling: bool = ball.is_own_pass_traveling(self)

	if has_possession:

		handle_on_ball(delta)

	elif not bool(ball.get("is_possessed")) and not own_pass_traveling:

		handle_loose_ball(delta)

	else:

		handle_off_ball(delta, own_pass_traveling)

	move_and_slide()
	_keep_inside_pitch()

	if ball.get("possessor") == self:
		ball.follow_player(global_position, facing_direction)

	previous_ball_position = ball.global_position
	queue_redraw()


# LOOSE-BALL HANDLING (chase the ball and collect it)

func handle_loose_ball(_delta: float) -> void:

	if bool(ball.get("is_possessed")):
		velocity = Vector2.ZERO
		return

	var airborne: bool = ball.is_ball_airborne()
	var ball_height: float = ball.get("height")
	var target_position: Vector2 = ball.global_position

	# A lofted pass meant for us: run to where it will land.
	if (
		ball_height > 0.0
		and str(ball.get("pass_type")) == "LOFTED"
		and ball.get("pass_receiver") == self
	):
		target_position = ball.get_lofted_landing_position()

	var to_ball := target_position - global_position
	var distance := to_ball.length()

	if distance > 0.001:
		facing_direction = to_ball.normalized()

	if not airborne and is_ball_in_receiving_range():

		var open_direction := get_open_space_direction()

		ball.request_possession(
			self,
			open_direction,
			velocity,
			first_touch_control,
			BALL_RECEIVE_DISTANCE
		)

		velocity = Vector2.ZERO
		return

	if distance > 0.001:
		velocity = to_ball.normalized() * MOVE_SPEED
	else:
		velocity = Vector2.ZERO


# OFF-BALL MOVEMENT (support when we have the ball, drop back when reds have it)

func handle_off_ball(delta: float, own_pass_traveling: bool) -> void:

	var ball_possessor = ball.get("possessor")
	var support_around_player: bool = (
		ball_possessor == controlled_player
		or own_pass_traveling
	)

	if support_around_player:
		move_to_support_position(delta)
	else:
		move_to_defensive_position()


func move_to_support_position(delta: float) -> void:

	support_timer -= delta

	if support_timer <= 0.0 or not is_support_target_valid():

		support_target = find_support_target()
		support_timer = SUPPORT_RETARGET_TIME

	var to_target := support_target - global_position
	var distance := to_target.length()

	if distance > ARRIVAL_TOLERANCE:

		var direction := to_target / distance
		direction = apply_red_avoidance(direction)

		facing_direction = direction
		velocity = direction * MOVE_SPEED

	else:

		velocity = Vector2.ZERO

		var to_ball := ball.global_position - global_position

		if to_ball.length_squared() > 0.001:
			facing_direction = to_ball.normalized()


func is_support_target_valid() -> bool:

	var player_pos := controlled_player.global_position
	var distance := player_pos.distance_to(support_target)

	if distance < SUPPORT_MIN_DISTANCE or distance > SUPPORT_MAX_DISTANCE:
		return false

	if get_nearest_red_distance(support_target) < SUPPORT_MIN_OPEN_DISTANCE:
		return false

	return is_lane_clear(
		player_pos,
		support_target,
		SUPPORT_LANE_BLOCK_DISTANCE
	)


func find_support_target() -> Vector2:

	var player_pos := controlled_player.global_position
	var best_position := global_position
	var best_score := -INF

	for angle in SUPPORT_ANGLES:

		var radians := deg_to_rad(float(angle))
		var forward_direction := Vector2(cos(radians), sin(radians))

		for distance_value in SUPPORT_DISTANCES:

			var candidate := clamp_point(
				player_pos
				+ forward_direction * float(distance_value)
			)

			var nearest_red := get_nearest_red_distance(candidate)

			var lane_clear := is_lane_clear(
				player_pos,
				candidate,
				SUPPORT_LANE_BLOCK_DISTANCE
			)

			var forward_progress := candidate.x - player_pos.x

			var score := nearest_red * 0.9 + forward_progress * 0.55

			score -= absf(
				candidate.y - PITCH_HEIGHT / 2.0
			) * 0.25

			if lane_clear:
				score += 180.0

			if nearest_red < SUPPORT_MIN_OPEN_DISTANCE:
				score -= 300.0

			if score > best_score:

				best_score = score
				best_position = candidate

	return best_position


func move_to_defensive_position() -> void:

	var ball_position := ball.global_position

	var target := Vector2(
		clampf(ball_position.x - 200.0, 90.0, 900.0),
		clampf(
			PITCH_HEIGHT / 2.0
			+ (ball_position.y - PITCH_HEIGHT / 2.0) * 0.4,
			180.0,
			920.0
		)
	)

	target = clamp_point(target)

	var to_target := target - global_position
	var distance := to_target.length()

	if distance > 20.0:

		var direction := to_target / distance
		direction = apply_red_avoidance(direction)

		facing_direction = direction
		velocity = direction * MOVE_SPEED

	else:

		velocity = Vector2.ZERO

		var to_ball := ball.global_position - global_position

		if to_ball.length_squared() > 0.001:
			facing_direction = to_ball.normalized()


# ON-BALL PLAY: DRIBBLE FORWARD, PASS WHILE RUNNING

func handle_on_ball(delta: float) -> void:

	if ai_state == AI_STATE.PASS_WINDUP:

		pass_windup_timer -= delta

		# Keep dribbling during the short wind-up: never stop to pass.
		move_dribbling()

		if pass_windup_timer <= 0.0:

			if not try_make_pass():

				ai_state = AI_STATE.DRIBBLING
				decision_timer = 0.15

		return

	ai_state = AI_STATE.DRIBBLING

	decision_timer -= delta

	move_dribbling()

	if decision_timer <= 0.0:

		decision_timer = PASS_DECISION_INTERVAL

		var plan := choose_pass_plan()

		if not plan.is_empty():

			chosen_pass_type = str(plan["type"])
			pass_windup_timer = PASS_WINDUP_TIME
			ai_state = AI_STATE.PASS_WINDUP

			print(
				"No. 10 winds up a ",
				chosen_pass_type,
				" pass while running."
			)


func get_dribble_direction() -> Vector2:

	# Near the right edge: cut back inside instead of shaking at the wall.
	if not dribble_cutting_back and global_position.x >= DRIBBLE_TARGET_X:
		dribble_cutting_back = true
	elif dribble_cutting_back and global_position.x <= DRIBBLE_CUTBACK_X:
		dribble_cutting_back = false

	if dribble_cutting_back:

		var cutback_point := Vector2(
			DRIBBLE_CUTBACK_X,
			PITCH_HEIGHT / 2.0
		)
		var to_cutback := cutback_point - global_position

		if to_cutback.length() > 30.0:
			return to_cutback.normalized()

		dribble_cutting_back = false

	var to_target := DRIBBLE_GOAL_POINT - global_position

	if to_target.length_squared() < 1.0:
		return Vector2.RIGHT

	return to_target.normalized()


func move_dribbling() -> void:

	var direction := get_dribble_direction()
	direction = apply_red_avoidance(direction)

	if direction.length_squared() < 0.001:
		velocity = Vector2.ZERO
		return

	movement_direction = direction
	facing_direction = direction
	velocity = direction * DRIBBLE_SPEED


func find_loft_target(
	receiver_pos: Vector2,
	receiver_velocity: Vector2,
	receiver_distance: float
) -> Vector2:

	if receiver_distance > MAX_LOFT_LAND_DISTANCE:
		return Vector2.INF

	var guess_distance := clampf(
		receiver_distance,
		MIN_LOFT_DISTANCE,
		MAX_LOFT_LAND_DISTANCE
	)

	var base_target: Vector2 = receiver_pos

	for _iteration in range(3):

		var loft_power: float = ball.get_lofted_power_for_distance(
			guess_distance
		)

		base_target = ball.get_lofted_pass_target(
			receiver_pos,
			receiver_velocity,
			loft_power
		)

		var new_distance := global_position.distance_to(base_target)

		if new_distance > MAX_LOFT_LAND_DISTANCE:
			return Vector2.INF

		guess_distance = maxf(new_distance, MIN_LOFT_DISTANCE)

	var forward := Vector2.RIGHT
	var side := Vector2(-forward.y, forward.x)
	var offsets: Array[Vector2] = [
		Vector2.ZERO,
		forward * 70.0,
		forward * 130.0,
		forward * 70.0 + side * 60.0,
		forward * 70.0 - side * 60.0,
		side * 70.0,
		-side * 70.0
	]

	var best_target := Vector2.INF
	var best_open := -1.0

	for offset in offsets:

		var candidate := clamp_point(base_target + offset)
		var candidate_distance := global_position.distance_to(candidate)

		if (
			candidate_distance < MIN_LOFT_DISTANCE
			or candidate_distance > MAX_LOFT_LAND_DISTANCE
		):
			continue

		var open_distance := get_nearest_red_distance(candidate)

		if open_distance > best_open:
			best_open = open_distance
			best_target = candidate

		if open_distance >= LOFT_LANDING_GOOD_OPEN:
			return candidate

	if best_open >= LOFT_LANDING_MIN_OPEN:
		return best_target

	return Vector2.INF


func choose_pass_plan() -> Dictionary:

	if not has_possession or not is_instance_valid(controlled_player):
		return {}

	var player_pos := controlled_player.global_position
	var distance := global_position.distance_to(player_pos)

	if distance < 60.0:
		return {}

	var pressure := is_under_pressure()
	var final_third := global_position.x >= FINAL_THIRD_X
	var player_ahead := player_pos.x > global_position.x + 20.0
	var receiver_marked := (
		get_nearest_red_distance(player_pos) <= RECEIVER_MARKED_DISTANCE
	)

	# Pass when No. 8 is ahead, when we are pressured, when we have
	# dribbled into the final third, or when No. 8 is tightly marked.
	if not pressure and not final_third and not player_ahead and not receiver_marked:
		return {}

	var normal_target: Vector2 = ball.get_lead_pass_target(
		global_position,
		player_pos,
		controlled_player.velocity,
		BALL_RECEIVE_DISTANCE
	)

	# Work out where a THROUGH ball should go: into the open space just
	# ahead of No. 8, in the direction he is running.
	var player_forward_speed := controlled_player.velocity.dot(Vector2.RIGHT)
	var player_speed := controlled_player.velocity.length()
	var player_running_forward := player_forward_speed > THROUGH_RUN_SPEED

	var through_possible := false
	var through_target := Vector2.ZERO

	if player_running_forward or pressure:

		var forward_direction := Vector2.RIGHT

		if player_speed > 5.0:
			forward_direction = controlled_player.velocity / player_speed

		through_target = clamp_point(
			normal_target
			+ forward_direction * THROUGH_PASS_AHEAD_DISTANCE
		)

		var through_gain := through_target.distance_to(normal_target)

		if (
			through_gain > 20.0
			and through_target.distance_to(player_pos) > 40.0
			and get_nearest_red_distance(through_target) >= THROUGH_MIN_SPACE
			and is_lane_clear(
				global_position,
				through_target,
				PASS_LANE_BLOCK_DISTANCE
			)
		):
			through_possible = true

	# 1) No. 8 IS RUNNING FORWARD INTO SPACE: play a THROUGH ball ahead
	# of him instead of passing to his feet.
	if player_running_forward and through_possible:
		return {
			"type": "THROUGH",
			"target": through_target
		}

	# 2) No. 8 IS TIGHTLY MARKED: chip it over the red defender.
	if receiver_marked:

		var marked_loft_target := find_loft_target(
			player_pos,
			controlled_player.velocity,
			distance
		)

		if marked_loft_target != Vector2.INF:
			return {
				"type": "LOFTED",
				"target": marked_loft_target
			}

	# 3) NORMAL GROUND PASS to No. 8 (to his feet / into his run).
	if (
		distance <= MAX_PASS_DISTANCE
		and is_lane_clear(
			global_position,
			normal_target,
			PASS_LANE_BLOCK_DISTANCE
		)
	):
		return {
			"type": "NORMAL",
			"target": normal_target
		}

	# 4) THROUGH PASS: the lane to No. 8 is blocked, so play the ball
	# into the space ahead of him (he is running, or we are pressured).
	if through_possible:
		return {
			"type": "THROUGH",
			"target": through_target
		}

	# 5) LOFTED PASS fallback: the ground lanes are blocked, chip it
	# over the defenders toward where No. 8 will be when it lands.
	var loft_target := find_loft_target(
		player_pos,
		controlled_player.velocity,
		distance
	)

	if loft_target != Vector2.INF:
		return {
			"type": "LOFTED",
			"target": loft_target
		}

	return {}


func try_make_pass() -> bool:

	if not has_possession:
		return false

	var plan := choose_pass_plan()

	if plan.is_empty():

		print("No. 10 keeps dribbling (pass lane closed).")
		return false

	var pass_type := str(plan["type"])
	var target: Vector2 = plan["target"]

	var passed: bool = ball.ai_pass_to_point(
		target,
		pass_type,
		controlled_player
	)

	if not passed:
		return false

	print("No. 10 plays a ", pass_type, " pass to No. 8 while running.")

	has_possession = false
	ai_state = AI_STATE.OFF_BALL_SUPPORT
	support_timer = 0.0
	chosen_pass_type = ""
	decision_timer = 0.0

	return true


func is_under_pressure() -> bool:

	for red in get_red_players():

		if global_position.distance_to(red.global_position) <= PRESSURE_RADIUS:
			return true

	return false


# RED PLAYER HELPERS

func get_red_players() -> Array[CharacterBody2D]:

	var reds: Array[CharacterBody2D] = []
	var parent_node: Node = get_parent()

	if parent_node == null:
		return reds

	# Find EVERY red opponent, whatever its node name is.
	for sibling in parent_node.get_children():

		if sibling == self or sibling == controlled_player:
			continue

		if not (sibling is CharacterBody2D):
			continue

		if is_red_player_node(sibling):
			reds.append(sibling as CharacterBody2D)

	return reds


func is_red_player_node(node: Node) -> bool:

	if not (node is CharacterBody2D):
		return false

	if node.has_method("try_tackle"):
		return true

	var node_script: Script = node.get_script()

	if node_script == null:
		return false

	return node_script.resource_path.to_lower().contains("opponent")


func get_nearest_red_distance(point: Vector2) -> float:

	var nearest := 9999.0

	for red in get_red_players():

		nearest = minf(
			nearest,
			point.distance_to(red.global_position)
		)

	return nearest


func is_lane_clear(
	start: Vector2,
	finish: Vector2,
	block_distance: float
) -> bool:

	var segment := finish - start

	if segment.length_squared() < 0.001:
		return false

	for red in get_red_players():

		var projection := (
			(red.global_position - start).dot(segment)
			/ segment.length_squared()
		)

		if projection < 0.0 or projection > 1.0:
			continue

		var closest_point := start + segment * projection

		if closest_point.distance_to(red.global_position) < block_distance:
			return false

	return true


func clamp_point(point: Vector2) -> Vector2:

	return Vector2(
		clampf(point.x, PITCH_MARGIN, PITCH_WIDTH - PITCH_MARGIN),
		clampf(point.y, PITCH_MARGIN, PITCH_HEIGHT - PITCH_MARGIN)
	)


# STEERING AROUND RED PLAYERS

func apply_red_avoidance(desired: Vector2) -> Vector2:

	var safe_desired := desired

	if safe_desired.length_squared() < 0.001:
		safe_desired = facing_direction

	if safe_desired.length_squared() < 0.001:
		safe_desired = Vector2.RIGHT

	safe_desired = safe_desired.normalized()

	# Steer SIDEWAYS around a red player, never backward. Backing off
	# when a red player stands in front lets the attack stall.
	var side_direction := Vector2(-safe_desired.y, safe_desired.x)
	var result := safe_desired

	for red in get_red_players():

		var offset := red.global_position - global_position
		var red_distance := offset.length()

		if red_distance >= AVOID_RADIUS or red_distance < 0.001:
			continue

		var to_red := offset / red_distance
		var forward_dot := safe_desired.dot(to_red)

		# Red players behind us do not block the run forward.
		if forward_dot < -0.2:
			continue

		var strength := (AVOID_RADIUS - red_distance) / AVOID_RADIUS
		var cross := safe_desired.cross(to_red)
		var side := 1.0

		if cross > 0.05:
			side = -1.0
		elif cross < -0.05:
			side = 1.0
		elif global_position.y > PITCH_HEIGHT / 2.0:
			side = 1.0
		else:
			side = -1.0

		result += side_direction * side * strength * AVOID_WEIGHT

	# Keep away from the touchlines.
	if global_position.x < PITCH_MARGIN + 25.0 and result.x < 0.0:
		result.x = 0.25
	elif (
		global_position.x > PITCH_WIDTH - PITCH_MARGIN - 25.0
		and result.x > 0.0
	):
		result.x = -0.25

	if global_position.y < PITCH_MARGIN + 25.0 and result.y < 0.0:
		result.y = 0.3
	elif (
		global_position.y > PITCH_HEIGHT - PITCH_MARGIN - 25.0
		and result.y > 0.0
	):
		result.y = -0.3

	if result.length_squared() < 0.001:
		return safe_desired

	return result.normalized()


# PICK THE MOST OPEN DIRECTION WHEN COLLECTING A LOOSE BALL

func get_open_space_direction() -> Vector2:

	var best_direction := facing_direction

	if best_direction.length_squared() < 0.001:
		best_direction = Vector2.RIGHT

	var best_score := -INF

	for direction in SPACE_DIRECTIONS:

		var candidate := clamp_point(
			global_position
			+ direction.normalized() * SPACE_RADIUS
		)

		var nearest_red := get_nearest_red_distance(candidate)
		var forward_progress := candidate.x - global_position.x

		var score := nearest_red + maxf(forward_progress, -80.0) * 0.4

		if score > best_score:

			best_score = score
			best_direction = direction.normalized()

	return best_direction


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


# APPEARANCE

func _draw() -> void:

	PLAYER_VISUAL.draw_player(
		self,
		PLAYER_COLOR,
		PLAYER_ACCENT_COLOR,
		shirt_number,
		facing_direction,
		velocity.length()
	)
	

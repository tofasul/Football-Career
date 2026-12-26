extends CharacterBody2D

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#D93636")
const OUTLINE_COLOR := Color.WHITE
const NUMBER_COLOR := Color.WHITE

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0
const PITCH_MARGIN := 45.0

@export var shirt_number: int = 0
@export var move_speed: float = 138.0
@export var dribble_speed: float = 92.0
@export var ball_receive_distance: float = 29.0

@export var attack_direction: Vector2 = Vector2.LEFT

const ARRIVAL_TOLERANCE := 12.0

const GOAL_POINT := Vector2(220.0, 550.0)
const DRIBBLE_TARGET_X := 220.0
const DRIBBLE_CUTBACK_X := 380.0

const PASS_DECISION_INTERVAL := 0.25
const CARRY_GRACE_TIME := 0.55
const CARRY_PASS_TIME := 1.4
const MAX_PASS_DISTANCE := 600.0
const THROUGH_PASS_AHEAD_DISTANCE := 85.0
const PASS_LANE_BLOCK_DISTANCE := 60.0
const PRESSURE_RADIUS := 85.0
const MIN_LOFT_DISTANCE := 120.0
const MAX_LOFT_LAND_DISTANCE := 520.0
const RECEIVER_MARKED_DISTANCE := 55.0
const LOFT_LANDING_MIN_OPEN := 32.0
const LOFT_LANDING_GOOD_OPEN := 75.0

const AVOID_RADIUS := 92.0
const AVOID_WEIGHT := 1.6

# SUPPORT RUNS
const SUPPORT_RETARGET_TIME := 0.45
const SUPPORT_MIN_DISTANCE := 120.0
const SUPPORT_MAX_DISTANCE := 430.0
const SUPPORT_LANE_BLOCK_DISTANCE := 55.0
const SUPPORT_MIN_OPEN_DISTANCE := 65.0
const SUPPORT_ANGLES := [-80.0, -55.0, -30.0, 0.0, 30.0, 55.0, 80.0]
const SUPPORT_DISTANCES := [150.0, 220.0, 300.0, 380.0]

# TACKLING (made easier for the player: shorter reach, slower reaction,
# lower success chance and a longer recovery time).
const TACKLE_DISTANCE := 52.0
const TACKLE_COOLDOWN := 1.15
const TACKLE_WINDUP_TIME := 0.45

const MIN_TACKLE_CHANCE := 0.12
const MAX_TACKLE_CHANCE := 0.42
const BEST_TACKLE_DISTANCE := 22.0

const MIN_ANGLE_MULTIPLIER := 0.65
const MAX_ATTACKER_MOVEMENT_PENALTY := 0.18
const MAX_CLOSING_BONUS := 0.04

# Reds now misplace some passes, so they lose the ball more often.
const RED_PASS_ERROR_DEGREES := 12.0

# MARKING
const MARK_GOAL_SIDE_DISTANCE := 38.0
const MARK_MOVE_TOLERANCE := 12.0

@onready var ball: RigidBody2D = get_node("../ball")
@onready var player: CharacterBody2D = get_node("../player")
@onready var teammate: CharacterBody2D = get_node("../teammate")

var partner: CharacterBody2D = null
var is_primary := true

var facing_direction := Vector2.LEFT
var has_possession := false
var tackle_cooldown := 0.0
var intercept_cooldown := 0.0
var press_time := 0.0
var carry_decision_timer := 0.0
var carry_grace_timer := 0.0
var carry_time := 0.0
var support_timer := 0.0
var support_target := Vector2.ZERO
var dribble_cutting_back := false
var previous_ball_position := Vector2.ZERO


func _ready() -> void:

	partner = find_red_partner()

	is_primary = name == "opponent"

	if partner != null and name != "opponent":

		if partner.name == "opponent":
			is_primary = false
		else:
			is_primary = get_index() < partner.get_index()

	elif partner == null:

		is_primary = true

	# Red #4 wears 4 and Red #5 wears 5 even if the scene forgot the export.
	if shirt_number <= 0:
		shirt_number = 4 if is_primary else 5

	# Safety net: if a red scene was saved without a position, put it
	# on its kick-off spot instead of the top-left corner.
	if global_position.length() < 10.0:
		if is_primary:
			global_position = Vector2(1150.0, 660.0)
		else:
			global_position = Vector2(1320.0, 480.0)

	carry_time = 0.0

	if attack_direction.length_squared() > 0.001:
		facing_direction = attack_direction.normalized()

	previous_ball_position = ball.global_position

	queue_redraw()


# Find the other red player, whatever its node name is.

func find_red_partner() -> CharacterBody2D:

	var parent_node: Node = get_parent()

	if parent_node == null:
		return null

	for sibling in parent_node.get_children():

		if sibling == self:
			continue

		if not (sibling is CharacterBody2D):
			continue

		if is_red_player_node(sibling):
			return sibling as CharacterBody2D

	return null


# Any CharacterBody2D that runs the red opponent AI counts as a red
# player, even if it was given its own copy of the script or another name.

func is_red_player_node(node: Node) -> bool:

	if node == null or node == self:
		return false

	if not (node is CharacterBody2D):
		return false

	if node.has_method("try_tackle"):
		return true

	var node_script: Script = node.get_script()

	if node_script == null:
		return false

	return node_script.resource_path.to_lower().contains("opponent")


func _physics_process(delta: float) -> void:

	tackle_cooldown = maxf(tackle_cooldown - delta, 0.0)
	intercept_cooldown = maxf(intercept_cooldown - delta, 0.0)
	carry_grace_timer = maxf(carry_grace_timer - delta, 0.0)

	if not is_instance_valid(ball):
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var had_possession := has_possession
	has_possession = ball.get("possessor") == self

	if has_possession and not had_possession:

		carry_grace_timer = CARRY_GRACE_TIME
		carry_decision_timer = 0.20
		carry_time = 0.0
		support_timer = 0.0
		dribble_cutting_back = false

	elif not has_possession and had_possession:

		carry_time = 0.0
		support_timer = 0.0

	var own_pass_traveling: bool = ball.is_own_pass_traveling(self)
	var ball_possessor = ball.get("possessor")

	if has_possession:

		handle_carrying(delta)

	elif not bool(ball.get("is_possessed")) and not own_pass_traveling:

		handle_loose_ball()

	elif (
		own_pass_traveling
		or (is_instance_valid(partner) and ball_possessor == partner)
	):

		handle_supporting_partner(delta)

	elif bool(ball.get("is_possessed")):

		var carrier: CharacterBody2D = get_blue_carrier()

		if carrier != null:
			handle_defending(delta, carrier)
		else:
			handle_supporting_partner(delta)

	else:

		handle_loose_ball()

	move_and_slide()
	_keep_inside_pitch()

	if ball.get("possessor") == self:
		ball.follow_player(global_position, facing_direction)

	previous_ball_position = ball.global_position


# LOOSE BALL / INTERCEPTIONS

func handle_loose_ball() -> void:

	press_time = 0.0

	if bool(ball.get("is_possessed")):
		velocity = Vector2.ZERO
		return

	# After a deflected interception we wait a moment before touching
	# the ball again.
	var can_collect := intercept_cooldown <= 0.0
	var airborne: bool = ball.is_ball_airborne()
	var pass_interceptable: bool = ball.is_pass_interceptable()
	var ball_height: float = ball.get("height")
	var target_position: Vector2 = ball.global_position

	# A lofted pass meant for us: run to where it will land.
	if (
		ball_height > 0.0
		and str(ball.get("pass_type")) == "LOFTED"
		and ball.get("pass_receiver") == self
	):
		target_position = ball.get_lofted_landing_position()

	elif can_collect and pass_interceptable:

		# A ground pass in flight: run toward the point on the pass line
		# where the ball will pass.
		target_position = ball.get_intercept_point(global_position)

	if can_collect and not airborne and is_ball_in_receiving_range():

		var approach_velocity := velocity
		velocity = Vector2.ZERO

		# Take the first touch toward the goal we attack.
		var touch_direction := attack_direction.normalized()

		if touch_direction.length_squared() < 0.001:
			touch_direction = facing_direction

		ball.request_possession(
			self,
			touch_direction,
			approach_velocity,
			1.0,
			ball_receive_distance
		)

		return

	var to_target := target_position - global_position
	var distance := to_target.length()

	if distance > 0.001:

		var direction := to_target / distance
		facing_direction = direction
		velocity = direction * move_speed

	else:

		velocity = Vector2.ZERO


func is_ball_in_receiving_range() -> bool:

	var current_ball_position := ball.global_position
	var segment := current_ball_position - previous_ball_position

	if segment.length_squared() < 0.001:

		return global_position.distance_to(
			current_ball_position
		) <= ball_receive_distance

	var projection := (
		(global_position - previous_ball_position).dot(segment)
		/ segment.length_squared()
	)

	projection = clampf(projection, 0.0, 1.0)

	var closest_point := previous_ball_position + segment * projection

	return global_position.distance_to(
		closest_point
	) <= ball_receive_distance


# CARRYING THE BALL: RUN AT THE LEFT GOAL, PASS WHEN NEEDED

func handle_carrying(delta: float) -> void:

	press_time = 0.0
	carry_time += delta

	var desired := get_dribble_direction()
	desired = apply_blue_avoidance(desired)

	if desired.length_squared() > 0.001:
		facing_direction = desired
		velocity = desired * dribble_speed
	else:
		velocity = Vector2.ZERO

	carry_decision_timer -= delta

	if carry_decision_timer <= 0.0:

		carry_decision_timer = PASS_DECISION_INTERVAL

		if carry_grace_timer <= 0.0 and is_instance_valid(partner):
			try_pass_to_partner()


func get_dribble_direction() -> Vector2:

	# Near the left edge: cut back inside instead of shaking at the wall.
	if not dribble_cutting_back and global_position.x <= DRIBBLE_TARGET_X:
		dribble_cutting_back = true
	elif dribble_cutting_back and global_position.x >= DRIBBLE_CUTBACK_X:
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

	var to_goal := GOAL_POINT - global_position

	if to_goal.length_squared() < 1.0:
		return Vector2.LEFT

	return to_goal.normalized()


func apply_blue_avoidance(desired: Vector2) -> Vector2:

	var safe_desired := desired

	if safe_desired.length_squared() < 0.001:
		safe_desired = facing_direction

	if safe_desired.length_squared() < 0.001:
		safe_desired = Vector2.LEFT

	safe_desired = safe_desired.normalized()

	# Steer SIDEWAYS around a blue player, never backward. Backing off
	# when a blue player stands in front lets the attack stall.
	var side_direction := Vector2(-safe_desired.y, safe_desired.x)
	var result := safe_desired

	for blue in get_blue_players():

		var offset := blue.global_position - global_position
		var blue_distance := offset.length()

		if blue_distance >= AVOID_RADIUS or blue_distance < 0.001:
			continue

		var to_blue := offset / blue_distance
		var forward_dot := safe_desired.dot(to_blue)

		# Blue players behind us do not block the run forward.
		if forward_dot < -0.2:
			continue

		var strength := (AVOID_RADIUS - blue_distance) / AVOID_RADIUS
		var cross := safe_desired.cross(to_blue)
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


func try_pass_to_partner() -> void:

	if not has_possession or not is_instance_valid(partner):
		return

	var partner_pos := partner.global_position
	var distance := global_position.distance_to(partner_pos)

	if distance < 60.0:
		return

	var under_pressure := is_under_pressure_from_blues()

	# We attack to the LEFT. The partner is a passing option when he is
	# level with us or ahead of us, or when he has caught up after we
	# carried the ball for a while.
	var partner_ahead := partner_pos.x < global_position.x + 30.0
	var partner_caught_up := partner_pos.x < global_position.x + 130.0
	var carried_long_enough := carry_time >= CARRY_PASS_TIME

	if (
		not under_pressure
		and not partner_ahead
		and not (carried_long_enough and partner_caught_up)
	):
		return

	var normal_target: Vector2 = ball.get_lead_pass_target(
		global_position,
		partner_pos,
		partner.velocity,
		ball_receive_distance
	)

	var pass_type := ""
	var target := Vector2.ZERO
	var partner_marked := (
		get_nearest_blue_distance(partner_pos) <= RECEIVER_MARKED_DISTANCE
	)

	# 1) PARTNER TIGHTLY MARKED: chip it over the blue defender.
	if partner_marked:

		var marked_loft_target := find_loft_target(
			partner_pos,
			partner.velocity,
			distance
		)

		if marked_loft_target != Vector2.INF:
			pass_type = "LOFTED"
			target = marked_loft_target

	# 2) NORMAL PASS into the partner's run.
	if pass_type == "":

		if (
			distance <= MAX_PASS_DISTANCE
			and is_lane_clear_to_blues(
				global_position,
				normal_target,
				PASS_LANE_BLOCK_DISTANCE
			)
		):
			pass_type = "NORMAL"
			target = normal_target

	# 3) THROUGH PASS into the space ahead of the partner
	if pass_type == "":

		var partner_speed := partner.velocity.length()
		var partner_forward_speed := -partner.velocity.x

		if partner_forward_speed > 25.0 or under_pressure:

			var forward_direction := Vector2.LEFT

			if partner_speed > 5.0:
				forward_direction = partner.velocity / partner_speed

			var through_target := clamp_point(
				normal_target
				+ forward_direction * THROUGH_PASS_AHEAD_DISTANCE
			)

			if (
				through_target.distance_to(normal_target) > 20.0
				and through_target.distance_to(partner_pos) > 40.0
			):

				if is_lane_clear_to_blues(
					global_position,
					through_target,
					PASS_LANE_BLOCK_DISTANCE
				):
					pass_type = "THROUGH"
					target = through_target

	# 4) LOFTED PASS fallback over the blue players
	if pass_type == "":

		var loft_target := find_loft_target(
			partner_pos,
			partner.velocity,
			distance
		)

		if loft_target != Vector2.INF:
			pass_type = "LOFTED"
			target = loft_target

	if pass_type == "":
		return

	# Reds are not perfect passers: aim a little off target.
	var aim_error := deg_to_rad(
		randf_range(-RED_PASS_ERROR_DEGREES, RED_PASS_ERROR_DEGREES)
	)
	var aim_vector := target - global_position

	if aim_vector.length_squared() > 0.001:
		target = clamp_point(
			global_position + aim_vector.rotated(aim_error)
		)

	var passed: bool = ball.ai_pass_to_point(
		target,
		pass_type,
		partner
	)

	if not passed:
		return

	print(
		get_label(),
		" plays a ",
		pass_type,
		" pass to ",
		get_partner_label(),
		" while running."
	)

	has_possession = false
	carry_grace_timer = 0.0
	carry_decision_timer = 0.2
	support_timer = 0.0

	var to_target := target - global_position

	if to_target.length_squared() > 0.001:
		facing_direction = to_target.normalized()


# Pick where a lofted pass should land so it clears the blue players.
# Returns Vector2.INF when no good landing spot is in range.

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

	var forward := Vector2.LEFT
	var side := Vector2(forward.y, -forward.x)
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

		var open_distance := get_nearest_blue_distance(candidate)

		if open_distance > best_open:
			best_open = open_distance
			best_target = candidate

		if open_distance >= LOFT_LANDING_GOOD_OPEN:
			return candidate

	if best_open >= LOFT_LANDING_MIN_OPEN:
		return best_target

	return Vector2.INF


# SUPPORT THE RED PARTNER (AND THE PASS WE JUST PLAYED)

func handle_supporting_partner(delta: float) -> void:

	press_time = 0.0
	support_timer -= delta

	if support_timer <= 0.0 or not is_support_target_valid():

		support_target = find_support_target()
		support_timer = SUPPORT_RETARGET_TIME

	var to_target := support_target - global_position
	var distance := to_target.length()

	if distance > ARRIVAL_TOLERANCE:

		var direction := to_target / distance
		direction = apply_blue_avoidance(direction)

		facing_direction = direction
		velocity = direction * move_speed

	else:

		velocity = Vector2.ZERO

		var to_ball := ball.global_position - global_position

		if to_ball.length_squared() > 0.001:
			facing_direction = to_ball.normalized()


func get_support_anchor() -> Vector2:

	if is_instance_valid(partner):
		return partner.global_position

	return ball.global_position


func is_support_target_valid() -> bool:

	var anchor := get_support_anchor()
	var distance := anchor.distance_to(support_target)

	if distance < SUPPORT_MIN_DISTANCE or distance > SUPPORT_MAX_DISTANCE:
		return false

	if get_nearest_blue_distance(support_target) < SUPPORT_MIN_OPEN_DISTANCE:
		return false

	return is_lane_clear_to_blues(
		anchor,
		support_target,
		SUPPORT_LANE_BLOCK_DISTANCE
	)


func find_support_target() -> Vector2:

	var anchor := get_support_anchor()
	var best_position := global_position
	var best_score := -INF

	for angle in SUPPORT_ANGLES:

		var radians := deg_to_rad(float(angle))
		var support_direction := Vector2.LEFT.rotated(radians)

		for distance_value in SUPPORT_DISTANCES:

			var candidate := clamp_point(
				anchor
				+ support_direction * float(distance_value)
			)

			var nearest_blue := get_nearest_blue_distance(candidate)

			var lane_clear := is_lane_clear_to_blues(
				anchor,
				candidate,
				SUPPORT_LANE_BLOCK_DISTANCE
			)

			var forward_left := anchor.x - candidate.x

			var score := nearest_blue * 0.9 + forward_left * 0.55

			score -= absf(
				candidate.y - PITCH_HEIGHT / 2.0
			) * 0.25

			if lane_clear:
				score += 180.0

			if nearest_blue < SUPPORT_MIN_OPEN_DISTANCE:
				score -= 300.0

			if score > best_score:

				best_score = score
				best_position = candidate

	return best_position


# DEFENDING: NEAREST RED PRESSES AND TACKLES, THE OTHER MARKS

func am_i_presser(carrier: CharacterBody2D) -> bool:

	if partner == null or not is_instance_valid(partner):
		return true

	var my_distance := global_position.distance_to(
		carrier.global_position
	)

	var partner_distance := partner.global_position.distance_to(
		carrier.global_position
	)

	if my_distance < partner_distance - 2.0:
		return true

	if partner_distance < my_distance - 2.0:
		return false

	# Same distance: Red #4 presses, Red #5 marks.
	return is_primary


func handle_defending(delta: float, carrier: CharacterBody2D) -> void:

	if am_i_presser(carrier):

		var carrier_velocity: Vector2 = carrier.velocity
		var target := clamp_point(
			carrier.global_position + carrier_velocity * 0.12
		)

		var to_target := target - global_position
		var distance := to_target.length()

		if distance > 1.0:

			var direction := to_target / distance
			facing_direction = direction
			velocity = direction * move_speed

		else:

			velocity = Vector2.ZERO
			face_ball()

		var carrier_distance := global_position.distance_to(
			carrier.global_position
		)

		# The red must stay close for a short moment before he can tackle,
		# which gives the player time to dribble or pass away.
		if carrier_distance <= TACKLE_DISTANCE:
			press_time += delta
			if press_time >= TACKLE_WINDUP_TIME:
				try_tackle(carrier)
		else:
			press_time = 0.0

		return

	press_time = 0.0

	# MARKER: stay goal-side of the other blue player. The reds attack
	# the LEFT goal, so their own goal is the RIGHT one.
	var other_blue: CharacterBody2D = get_other_blue(carrier)
	var mark_target := Vector2.ZERO
	var own_goal_point := Vector2(PITCH_WIDTH, PITCH_HEIGHT / 2.0)

	if other_blue != null:

		var to_own_goal := own_goal_point - other_blue.global_position
		var goal_side := Vector2.RIGHT

		if to_own_goal.length_squared() > 0.001:
			goal_side = to_own_goal.normalized()

		mark_target = clamp_point(
			other_blue.global_position
			+ goal_side * MARK_GOAL_SIDE_DISTANCE
		)

	else:

		var to_own_goal := own_goal_point - carrier.global_position
		var goal_side := Vector2.RIGHT

		if to_own_goal.length_squared() > 0.001:
			goal_side = to_own_goal.normalized()

		mark_target = clamp_point(
			carrier.global_position + goal_side * 130.0
		)

	var to_mark := mark_target - global_position
	var mark_distance := to_mark.length()

	if mark_distance > MARK_MOVE_TOLERANCE:

		var direction := to_mark / mark_distance

		if is_instance_valid(partner):

			var partner_offset := global_position - partner.global_position
			var partner_distance := partner_offset.length()

			if partner_distance < 55.0 and partner_distance > 0.001:

				direction += partner_offset.normalized() * 0.6
				direction = direction.normalized()

		facing_direction = direction
		velocity = direction * move_speed

	else:

		velocity = Vector2.ZERO
		face_ball()


# TACKLE SUCCESS CALCULATION (same formula for No. 8 or No. 10)

func calculate_tackle_chance(
	carrier: CharacterBody2D,
	distance: float
) -> float:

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

	var to_carrier := (
		global_position - carrier.global_position
	).normalized()

	var carrier_facing: Vector2 = carrier.get("facing_direction")

	if carrier_facing.length_squared() < 0.001:
		carrier_facing = Vector2.RIGHT

	carrier_facing = carrier_facing.normalized()

	var angle_alignment := clampf(
		carrier_facing.dot(to_carrier),
		0.0,
		1.0
	)

	var angle_multiplier := lerpf(
		MIN_ANGLE_MULTIPLIER,
		1.0,
		angle_alignment
	)

	chance *= angle_multiplier

	var attacker_speed: float = carrier.velocity.length()

	var movement_penalty := clampf(
		attacker_speed / 250.0,
		0.0,
		1.0
	) * MAX_ATTACKER_MOVEMENT_PENALTY

	chance -= movement_penalty

	var closing_direction := (
		carrier.global_position - global_position
	).normalized()

	var closing_speed := velocity.dot(closing_direction)

	var closing_bonus := clampf(
		closing_speed / move_speed,
		0.0,
		1.0
	) * MAX_CLOSING_BONUS

	chance += closing_bonus

	return clampf(chance, 0.05, MAX_TACKLE_CHANCE)


func try_tackle(carrier: CharacterBody2D) -> void:

	if tackle_cooldown > 0.0:
		return

	if carrier == null or not is_instance_valid(carrier):
		return

	if ball.get("possessor") != carrier:
		return

	var distance := global_position.distance_to(
		carrier.global_position
	)

	if distance > TACKLE_DISTANCE:
		return

	tackle_cooldown = TACKLE_COOLDOWN

	var success_chance := calculate_tackle_chance(carrier, distance)

	if randf() > success_chance:

		print(
			get_label(),
			" failed to tackle. Chance: ",
			roundi(success_chance * 100.0),
			"%"
		)

		return

	var carry_direction := attack_direction.normalized()

	if carry_direction.length_squared() < 0.001:
		carry_direction = facing_direction

	var won: bool = ball.transfer_possession(
		self,
		carry_direction,
		velocity,
		1.0
	)

	if won:

		has_possession = true
		carry_grace_timer = CARRY_GRACE_TIME
		carry_decision_timer = 0.2
		facing_direction = carry_direction

		ball.follow_player(
			global_position,
			facing_direction
		)

		print(get_label(), " won the ball!")


# BLUE PLAYER HELPERS (No. 8 and No. 10)

func get_blue_players() -> Array[CharacterBody2D]:

	var blues: Array[CharacterBody2D] = []

	if is_instance_valid(player):
		blues.append(player)

	if is_instance_valid(teammate):
		blues.append(teammate)

	return blues


func get_blue_carrier() -> CharacterBody2D:

	var ball_possessor = ball.get("possessor")

	if ball_possessor == player:
		return player

	if ball_possessor == teammate:
		return teammate

	return null


func get_other_blue(carrier: CharacterBody2D) -> CharacterBody2D:

	for blue in get_blue_players():

		if blue != carrier:
			return blue

	return null


func get_nearest_blue_distance(point: Vector2) -> float:

	var nearest := 9999.0

	for blue in get_blue_players():

		nearest = minf(
			nearest,
			point.distance_to(blue.global_position)
		)

	return nearest


func is_lane_clear_to_blues(
	start: Vector2,
	finish: Vector2,
	block_distance: float
) -> bool:

	var segment := finish - start

	if segment.length_squared() < 0.001:
		return false

	for blue in get_blue_players():

		var projection := (
			(blue.global_position - start).dot(segment)
			/ segment.length_squared()
		)

		if projection < 0.0 or projection > 1.0:
			continue

		var closest_point := start + segment * projection

		if closest_point.distance_to(blue.global_position) < block_distance:
			return false

	return true


func is_under_pressure_from_blues() -> bool:

	for blue in get_blue_players():

		if global_position.distance_to(blue.global_position) <= PRESSURE_RADIUS:
			return true

	return false


func clamp_point(point: Vector2) -> Vector2:

	return Vector2(
		clampf(point.x, PITCH_MARGIN, PITCH_WIDTH - PITCH_MARGIN),
		clampf(point.y, PITCH_MARGIN, PITCH_HEIGHT - PITCH_MARGIN)
	)


func face_ball() -> void:

	var to_ball := ball.global_position - global_position

	if to_ball.length_squared() > 0.001:
		facing_direction = to_ball.normalized()


func get_label() -> String:

	return "Red #" + str(shirt_number)


func get_partner_label() -> String:

	if is_instance_valid(partner):
		return "Red #" + str(int(partner.get("shirt_number")))

	return "Red #5"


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

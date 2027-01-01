
extends RigidBody2D

const BALL_RADIUS := 9.0

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

# Dribbling
const DRIBBLE_DISTANCE := 27.0

# First touch
const FIRST_TOUCH_SETTLE_SPEED := 100.0
const MAX_FIRST_TOUCH_DISTANCE := 36.0

# Shooting
const MIN_SHOT_SPEED := 220.0
const MAX_SHOT_SPEED := 900.0

# Normal passing
const MIN_NORMAL_PASS_SPEED := 250.0
const MAX_NORMAL_PASS_SPEED := 600.0

# Through passing
const MIN_THROUGH_PASS_SPEED := 350.0
const MAX_THROUGH_PASS_SPEED := 750.0

var is_possessed := false

var first_touch_offset := Vector2.ZERO

var original_collision_layer: int
var original_collision_mask: int


func _ready() -> void:
	gravity_scale = 0.0
	mass = 0.45
	linear_damp = 1.5
	angular_damp = 2.0
	lock_rotation = true

	original_collision_layer = collision_layer
	original_collision_mask = collision_mask

	contact_monitor = true
	max_contacts_reported = 4

	queue_redraw()


func _physics_process(delta: float) -> void:
	# Gradually settle the first touch
	if is_possessed and first_touch_offset.length_squared() > 0.01:
		first_touch_offset = first_touch_offset.move_toward(
			Vector2.ZERO,
			FIRST_TOUCH_SETTLE_SPEED * delta
		)


# POSSESSION

func acquire_possession(_player: Node2D) -> bool:
	return receive_ball(
		_player,
		Vector2.RIGHT,
		Vector2.ZERO,
		1.0
	)


# FIRST TOUCH AND RECEIVING

func receive_ball(
	_player: Node2D,
	movement_direction: Vector2,
	player_velocity: Vector2,
	control_quality: float
) -> bool:

	if is_possessed:
		return false

	# Remember incoming ball speed before stopping it
	var incoming_velocity: Vector2 = linear_velocity
	var incoming_speed: float = incoming_velocity.length()

	# Determine intended touch direction
	var touch_direction := movement_direction.normalized()

	if touch_direction.length_squared() < 0.001:
		touch_direction = Vector2.RIGHT

	# Slightly account for incoming ball direction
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

	# Calculate first-touch quality
	var quality := clampf(
		control_quality,
		0.0,
		1.0
	)

	# Faster incoming passes create longer touches
	var incoming_touch := clampf(
		(incoming_speed - 180.0) * 0.05,
		0.0,
		28.0
	)

	# Moving quickly can also push the ball farther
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

	# Create the initial first-touch offset
	first_touch_offset = touch_direction * touch_distance

	# Take possession
	is_possessed = true

	collision_layer = 0
	collision_mask = 0

	freeze = true
	sleeping = false

	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0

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

func prepare_release() -> void:
	is_possessed = false

	first_touch_offset = Vector2.ZERO

	collision_layer = original_collision_layer
	collision_mask = original_collision_mask

	freeze = false
	sleeping = false


# SHOOTING

func release_ball(direction: Vector2, power: float) -> void:
	if not is_possessed:
		return

	prepare_release()

	var shot_power := clampf(power, 0.0, 1.0)

	var shot_speed := lerpf(
		MIN_SHOT_SPEED,
		MAX_SHOT_SPEED,
		shot_power
	)

	linear_velocity = direction.normalized() * shot_speed


# NORMAL PASS

func pass_ball(direction: Vector2, power: float) -> void:
	if not is_possessed:
		return

	prepare_release()

	var pass_power := clampf(power, 0.0, 1.0)

	var pass_speed := lerpf(
		MIN_NORMAL_PASS_SPEED,
		MAX_NORMAL_PASS_SPEED,
		pass_power
	)

	linear_velocity = direction.normalized() * pass_speed


# THROUGH PASS

func through_pass(direction: Vector2, power: float) -> void:
	if not is_possessed:
		return

	prepare_release()

	var pass_power := clampf(power, 0.0, 1.0)

	var pass_speed := lerpf(
		MIN_THROUGH_PASS_SPEED,
		MAX_THROUGH_PASS_SPEED,
		pass_power
	)

	linear_velocity = direction.normalized() * pass_speed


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


# BALL APPEARANCE

func _draw() -> void:
	draw_circle(
		Vector2(2, 3),
		BALL_RADIUS,
		Color(0, 0, 0, 0.25)
	)

	draw_circle(
		Vector2.ZERO,
		BALL_RADIUS,
		Color.WHITE
	)

	draw_circle(
		Vector2.ZERO,
		3.0,
		Color.BLACK
	)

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

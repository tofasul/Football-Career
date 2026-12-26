extends CharacterBody2D

@export var movement_speed: float = 200.0
@export_range(0.0, 1.0, 0.05) var first_touch_control: float = 0.75
@export var max_stamina: float = 100.0

const PLAYER_VISUAL = preload("res://scenes/players/player_visual.gd")

const PLAYER_RADIUS := 17.0
const PLAYER_COLOR := Color("#2475E8")
const PLAYER_ACCENT_COLOR := Color("#7FB6FF")
const SELECTION_RING_COLOR := Color("#7DD3FC")

const PITCH_WIDTH := 1800.0
const PITCH_HEIGHT := 1100.0

const SPRINT_SPEED := 250.0
const SPRINT_THRESHOLD := 0.95
const DEADZONE := 0.08

# STAMINA (sprint fatigue and recovery)
const SPRINT_STAMINA_DRAIN := 12.0
const RUN_STAMINA_RECOVERY := 8.0
const STAND_STAMINA_RECOVERY := 18.0
const EXHAUSTED_RECOVERY_THRESHOLD := 20.0
const SPRINT_FATIGUE_MIN_FACTOR := 0.80

# STAMINA HUD (screen-space card in the bottom-right corner)
const STAMINA_HUD_WIDTH := 248.0
const STAMINA_HUD_HEIGHT := 48.0
const STAMINA_HUD_MARGIN_RIGHT := 16.0
const STAMINA_HUD_MARGIN_BOTTOM := 10.0
const STAMINA_HUD_CORNER_RADIUS := 14

const BALL_TOUCH_DISTANCE := 29.0
const RECEIVE_LOCKOUT := 0.35
const MAX_CHARGE_TIME := 2.0

# STANDING TACKLE
const TACKLE_DISTANCE := 68.0
const TACKLE_CONTACT_DISTANCE := 46.0
const BEST_TACKLE_DISTANCE := 24.0
const TACKLE_LUNGE_TIME := 0.36
const TACKLE_LUNGE_SPEED := 230.0
const TACKLE_COOLDOWN := 0.75
const FAILED_TACKLE_COOLDOWN := 0.45

const FRONT_SUCCESS_CHANCE := 0.85
const SIDE_SUCCESS_CHANCE := 0.60
const BEHIND_SUCCESS_CHANCE := 0.25
const PERFECT_TIMING_DISTANCE := 42.0
const PERFECT_TIMING_BONUS := 0.10
const MAX_CLOSING_BONUS := 0.10
const MIN_TACKLE_CHANCE := 0.10
const MAX_TACKLE_CHANCE := 0.95

# INTERCEPTION LUNGE (loose ball, nobody has possession)
const INTERCEPT_START_DISTANCE := 85.0
const INTERCEPT_LUNGE_TIME := 0.30
const INTERCEPT_LUNGE_SPEED := 190.0

# SHOT ACCURACY & FINISHING
const MAX_MOVEMENT_ACCURACY_PENALTY := 0.45
const MAX_TURN_ACCURACY_PENALTY := 0.25
const TURN_PENALTY_DECAY := 2.0

const MAX_SHOT_PRESSURE_PENALTY := 0.20
const SHOT_PRESSURE_RADIUS := 120.0
const MAX_SHOT_POWER_PENALTY := 0.10

# Finishing: easier close to the opponent's goal, harder from long range.
const OPPONENT_GOAL_CENTER := Vector2(PITCH_WIDTH, PITCH_HEIGHT / 2.0)
const CLOSE_RANGE_DISTANCE := 220.0
const MAX_FINISHING_BONUS := 0.10
const LONG_RANGE_START := 420.0
const LONG_RANGE_FULL := 750.0
const MAX_LONG_RANGE_PENALTY := 0.20
const MIN_SHOT_ACCURACY := 0.30

# PASS ACCURACY & ASSISTANCE
const MAX_PASS_MOVEMENT_PENALTY := 0.30
const MAX_PASS_PRESSURE_PENALTY := 0.35
const PASS_PRESSURE_RADIUS := 110.0
const MAX_PASS_POWER_PENALTY := 0.15
const MAX_PASS_DISTANCE_PENALTY := 0.12
const PASS_DISTANCE_PENALTY_START := 300.0
const PASS_DISTANCE_PENALTY_FULL := 600.0
const THROUGH_PASS_ACCURACY_PENALTY := 0.08
const LOFTED_PASS_ACCURACY_PENALTY := 0.10
const MIN_PASS_ACCURACY := 0.35

const PASS_ASSIST_CONE_DEGREES := 55.0
const PASS_ASSIST_CENTER_STRENGTH := 0.9
const PASS_ASSIST_EDGE_STRENGTH := 0.35
const THROUGH_PASS_AHEAD_DISTANCE := 85.0

@onready var joystick: Control = get_node("../Mobilecontrols/Joystick")
@onready var sprint_button: Control = get_node("../Mobilecontrols/sprintbutton")
@onready var shoot_button: Control = get_node("../Mobilecontrols/shootbutton")
@onready var pass_button: Control = get_node("../Mobilecontrols/passbutton")
@onready var tackle_button: Control = get_node("../Mobilecontrols/tacklebutton")

@onready var ball: RigidBody2D = get_node("../ball")
@onready var teammate: CharacterBody2D = get_node("../teammate")

var facing_direction := Vector2.RIGHT
var has_possession := false

var previous_ball_position := Vector2.ZERO

var previous_shoot_pressed := false
var is_charging_shot := false
var shot_charge := 0.0

var tackle_cooldown := 0.0
var receive_lockout := 0.0

# STANDING TACKLE STATE
var tackle_active := false
var tackle_timer := 0.0
var tackle_timing_bonus := 0.0
var tackle_direction := Vector2.RIGHT
var tackle_target: CharacterBody2D = null

# INTERCEPTION LUNGE STATE
var intercept_active := false
var intercept_timer := 0.0
var intercept_direction := Vector2.RIGHT

# SHARED TURN PENALTY (used by shots and passes)
var turn_accuracy_penalty := 0.0
var current_movement_speed := 0.0

# STAMINA STATE
var stamina := 100.0
var displayed_stamina := 100.0
var is_sprinting := false
var is_exhausted := false

# STAMINA HUD NODES (built in code so no scene change is needed)
var stamina_hud_layer: CanvasLayer = null
var stamina_hud_control: Control = null


func _ready() -> void:

	stamina = maxf(max_stamina, 1.0)
	displayed_stamina = stamina
	is_sprinting = false
	is_exhausted = false

	setup_stamina_hud()

	previous_ball_position = ball.global_position

	queue_redraw()


func _physics_process(delta: float) -> void:

	has_possession = ball.get("possessor") == self

	tackle_cooldown = maxf(tackle_cooldown - delta, 0.0)
	receive_lockout = maxf(receive_lockout - delta, 0.0)

	turn_accuracy_penalty = move_toward(
		turn_accuracy_penalty,
		0.0,
		TURN_PENALTY_DECAY * delta
	)

	var input_direction: Vector2 = joystick.direction
	var input_strength := minf(input_direction.length(), 1.0)

	var direction := Vector2.ZERO
	var current_speed := 0.0

	var can_control_movement: bool = (
		input_strength > DEADZONE
		and not tackle_active
		and not intercept_active
	)

	# Full stick + SPRINT held = sprinting, as long as stamina remains.
	# Typed on purpose: the button scripts are loaded dynamically, so
	# Godot cannot guess the type of "sprint_button.is_pressed".
	var wants_sprint: bool = (
		can_control_movement
		and input_strength >= SPRINT_THRESHOLD
		and bool(sprint_button.is_pressed)
	)

	update_stamina(delta, wants_sprint, can_control_movement)

	# The joystick cannot steer you during a committed tackle or
	# interception lunge.
	if can_control_movement:

		direction = input_direction.normalized()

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

		if is_sprinting:
			current_speed = get_current_sprint_speed()

	# A standing tackle is a short committed lunge toward the opponent.
	if tackle_active:
		direction = tackle_direction
		current_speed = TACKLE_LUNGE_SPEED
		facing_direction = tackle_direction

	# A loose-ball interception is a short committed stretch toward
	# where the ball will be. It stops the moment the ball is collected.
	if intercept_active and not has_possession:
		direction = intercept_direction
		current_speed = INTERCEPT_LUNGE_SPEED
		facing_direction = intercept_direction

	velocity = direction * current_speed
	current_movement_speed = current_speed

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

	handle_tackling(delta)
	handle_shooting(delta)
	handle_passing()

	previous_ball_position = ball.global_position

	queue_redraw()
	refresh_stamina_hud(delta)


# STAMINA

func update_stamina(
	delta: float,
	wants_sprint: bool,
	is_moving: bool
) -> void:

	if wants_sprint and not is_exhausted and stamina > 0.0:

		is_sprinting = true
		stamina = maxf(stamina - SPRINT_STAMINA_DRAIN * delta, 0.0)

		if stamina <= 0.0:

			stamina = 0.0
			is_exhausted = true
			is_sprinting = false

			print(
				"STAMINA EMPTY: sprint locked until ",
				int(EXHAUSTED_RECOVERY_THRESHOLD),
				"%."
			)

		return

	is_sprinting = false

	var recovery_rate := RUN_STAMINA_RECOVERY

	if not is_moving:
		recovery_rate = STAND_STAMINA_RECOVERY

	stamina = minf(stamina + recovery_rate * delta, max_stamina)

	if is_exhausted and stamina >= EXHAUSTED_RECOVERY_THRESHOLD:

		is_exhausted = false

		print("STAMINA RECOVERED: sprint available again.")


func get_current_sprint_speed() -> float:

	var stamina_ratio := clampf(
		stamina / maxf(max_stamina, 1.0),
		0.0,
		1.0
	)

	var speed_factor := lerpf(
		SPRINT_FATIGUE_MIN_FACTOR,
		1.0,
		stamina_ratio
	)

	return SPRINT_SPEED * speed_factor


# STAMINA HUD (bottom-right corner of the screen, like a sports game)

func setup_stamina_hud() -> void:

	stamina_hud_layer = CanvasLayer.new()
	stamina_hud_layer.name = "StaminaHudLayer"
	stamina_hud_layer.layer = 20

	add_child(stamina_hud_layer)

	stamina_hud_control = Control.new()
	stamina_hud_control.name = "StaminaHud"
	stamina_hud_control.mouse_filter = Control.MOUSE_FILTER_IGNORE

	stamina_hud_layer.add_child(stamina_hud_control)

	# Fill the whole screen so the card can always sit in the real
	# bottom-right corner, even if the screen size changes.
	stamina_hud_control.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	stamina_hud_control.draw.connect(_draw_stamina_hud)


func refresh_stamina_hud(delta: float) -> void:

	if not is_instance_valid(stamina_hud_control):
		return

	# The bar eases toward the real stamina value instead of jumping.
	displayed_stamina = lerpf(
		displayed_stamina,
		stamina,
		clampf(delta * 14.0, 0.0, 1.0)
	)

	if absf(displayed_stamina - stamina) < 0.05:
		displayed_stamina = stamina

	stamina_hud_control.queue_redraw()


func _draw_stamina_hud() -> void:

	if not is_instance_valid(stamina_hud_control):
		return

	var canvas: Control = stamina_hud_control
	var hud_size: Vector2 = canvas.size

	if hud_size.x < 100.0 or hud_size.y < 100.0:
		return

	var font: Font = ThemeDB.fallback_font
	var stamina_ratio := clampf(
		displayed_stamina / maxf(max_stamina, 1.0),
		0.0,
		1.0
	)

	var accent := get_stamina_hud_color(stamina_ratio)
	var pulse := 1.0

	if is_exhausted:
		accent = Color("#EF4444")
		pulse = 0.55 + 0.45 * absf(
			sin(float(Time.get_ticks_msec()) * 0.006)
		)

	# The card border glows softly in the bar colour.
	var card_border_color := Color(1.0, 1.0, 1.0, 0.16)

	if is_exhausted:
		card_border_color = Color(1.0, 0.42, 0.42, 0.25 + 0.45 * pulse)
	elif is_sprinting:
		card_border_color = Color(accent.r, accent.g, accent.b, 0.55)

	var card_rect := Rect2(
		Vector2(
			hud_size.x - STAMINA_HUD_MARGIN_RIGHT - STAMINA_HUD_WIDTH,
			hud_size.y - STAMINA_HUD_MARGIN_BOTTOM - STAMINA_HUD_HEIGHT
		),
		Vector2(STAMINA_HUD_WIDTH, STAMINA_HUD_HEIGHT)
	)

	var card_left := card_rect.position.x
	var card_top := card_rect.position.y

	# Soft drop shadow under the card.
	canvas.draw_style_box(
		make_hud_style(
			Color(0.0, 0.0, 0.0, 0.30),
			STAMINA_HUD_CORNER_RADIUS
		),
		Rect2(card_rect.position + Vector2(0.0, 3.0), card_rect.size)
	)

	# Dark glass-like card with a thin bright border.
	canvas.draw_style_box(
		make_hud_style(
			Color(0.045, 0.075, 0.135, 0.88),
			STAMINA_HUD_CORNER_RADIUS,
			card_border_color,
			1
		),
		card_rect
	)

	# Subtle glass sheen along the top edge of the card.
	canvas.draw_style_box(
		make_hud_style(Color(1.0, 1.0, 1.0, 0.07), 2),
		Rect2(card_left + 18.0, card_top + 1.5, STAMINA_HUD_WIDTH - 36.0, 2.0)
	)

	# Thin accent line on the left edge of the card.
	canvas.draw_style_box(
		make_hud_style(
			Color(accent.r, accent.g, accent.b, 0.9 * pulse),
			2
		),
		Rect2(card_left + 1.0, card_top + 12.0, 3.0, STAMINA_HUD_HEIGHT - 24.0)
	)

	# Round lightning-bolt badge on the left.
	var icon_center := Vector2(card_left + 29.0, card_top + 24.0)
	var icon_radius := 16.0

	canvas.draw_circle(
		icon_center,
		icon_radius,
		Color(accent.r, accent.g, accent.b, 0.16 * pulse)
	)

	canvas.draw_arc(
		icon_center,
		icon_radius,
		0.0,
		TAU,
		40,
		Color(accent.r, accent.g, accent.b, 0.75 * pulse),
		2.0,
		true
	)

	var bolt_color := accent.lightened(0.25)
	bolt_color.a = pulse
	var bolt := PackedVector2Array([
		icon_center + Vector2(2.0, -9.0),
		icon_center + Vector2(-5.0, 1.0),
		icon_center + Vector2(-0.5, 1.0),
		icon_center + Vector2(-2.0, 9.0),
		icon_center + Vector2(5.0, -2.0),
		icon_center + Vector2(0.5, -2.0)
	])

	canvas.draw_colored_polygon(bolt, bolt_color)

	# Text row: "STAMINA" on the left, percentage / status on the right.
	var text_left := card_left + 54.0
	var text_right := card_left + STAMINA_HUD_WIDTH - 14.0
	var label_baseline := card_top + 18.0

	canvas.draw_string(
		font,
		Vector2(text_left, label_baseline),
		"STAMINA",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		11,
		Color(0.58, 0.64, 0.72, 1.0)
	)

	var percent_text := str(roundi(stamina_ratio * 100.0)) + "%"
	var status_text := percent_text
	var status_color := Color(0.97, 0.98, 0.99, 1.0)

	if is_exhausted:
		status_text = "EXHAUSTED"
		status_color = Color(1.0, 0.42, 0.42, pulse)
	elif is_sprinting:
		status_text = "SPRINTING " + percent_text
		status_color = accent.lightened(0.22)

	var status_size := font.get_string_size(
		status_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		11
	)

	canvas.draw_string(
		font,
		Vector2(text_right - status_size.x, label_baseline),
		status_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		11,
		status_color
	)

	# Bar track.
	var track_rect := Rect2(
		Vector2(text_left, card_top + 25.0),
		Vector2(text_right - text_left, 10.0)
	)

	# Soft glow behind the bar while sprinting.
	if is_sprinting and not is_exhausted:
		canvas.draw_style_box(
			make_hud_style(
				Color(accent.r, accent.g, accent.b, 0.16),
				7
			),
			track_rect.grow(3.0)
		)

	canvas.draw_style_box(
		make_hud_style(
			Color(0.03, 0.05, 0.09, 0.95),
			5,
			Color(1.0, 1.0, 1.0, 0.10),
			1
		),
		track_rect
	)

	# Bar fill (inset 2 px so the dark track frames it).
	if stamina_ratio > 0.0:

		var fill_width := (track_rect.size.x - 4.0) * stamina_ratio

		if fill_width < 3.0:
			fill_width = 3.0

		var fill_rect := Rect2(
			track_rect.position + Vector2(2.0, 2.0),
			Vector2(fill_width, track_rect.size.y - 4.0)
		)

		var fill_color := Color(accent.r, accent.g, accent.b, pulse)

		canvas.draw_style_box(
			make_hud_style(fill_color, 3),
			fill_rect
		)

		# Small glossy highlight along the top of the fill.
		if fill_width > 8.0:
			canvas.draw_style_box(
				make_hud_style(Color(1.0, 1.0, 1.0, 0.28), 2),
				Rect2(
					fill_rect.position + Vector2(2.0, 1.0),
					Vector2(fill_width - 4.0, 1.5)
				)
			)


func get_stamina_hud_color(stamina_ratio: float) -> Color:

	var red := Color("#EF4444")
	var amber := Color("#F59E0B")
	var green := Color("#22C55E")

	if stamina_ratio <= 0.5:
		return red.lerp(
			amber,
			clampf(stamina_ratio / 0.5, 0.0, 1.0)
		)

	return amber.lerp(
		green,
		clampf((stamina_ratio - 0.5) / 0.5, 0.0, 1.0)
	)


func make_hud_style(
	background_color: Color,
	corner_radius: int,
	border_color: Color = Color.TRANSPARENT,
	border_width: int = 0
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = background_color
	style.corner_radius_top_left = corner_radius
	style.corner_radius_top_right = corner_radius
	style.corner_radius_bottom_left = corner_radius
	style.corner_radius_bottom_right = corner_radius
	style.border_color = border_color
	style.border_width_left = border_width
	style.border_width_right = border_width
	style.border_width_top = border_width
	style.border_width_bottom = border_width
	style.anti_aliasing = true

	return style


# RED PLAYER HELPERS (Red #4 and Red #5)

func get_red_players() -> Array[CharacterBody2D]:

	var reds: Array[CharacterBody2D] = []
	var parent_node: Node = get_parent()

	if parent_node == null:
		return reds

	# Find EVERY red opponent, whatever its node name is.
	for sibling in parent_node.get_children():

		if sibling == self or sibling == teammate:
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

	var nearest := INF

	for red in get_red_players():

		nearest = minf(
			nearest,
			point.distance_to(red.global_position)
		)

	return nearest


func get_red_carrying_ball() -> CharacterBody2D:

	var ball_possessor = ball.get("possessor")

	for red in get_red_players():

		if ball_possessor == red:
			return red

	return null


# SHOOTING DIRECTION

func get_shooting_direction() -> Vector2:

	var aim_input: Vector2 = joystick.direction

	if aim_input.length() > DEADZONE:
		return aim_input.normalized()

	return facing_direction.normalized()


# PASS AIM & ASSISTANCE

func get_passing_direction() -> Vector2:

	var aim_input: Vector2 = joystick.direction

	if aim_input.length() > DEADZONE:
		return aim_input.normalized()

	if facing_direction.length_squared() > 0.001:
		return facing_direction.normalized()

	return Vector2.RIGHT


func get_pass_pressure() -> float:

	var opponent_distance := get_nearest_red_distance(global_position)

	if opponent_distance == INF:
		return 0.0

	return clampf(
		(PASS_PRESSURE_RADIUS - opponent_distance)
		/ PASS_PRESSURE_RADIUS,
		0.0,
		1.0
	)


# Aim at No. 10 when the stick points roughly at him.
# pass_type is "NORMAL", "THROUGH" or "LOFTED".
# Returns the final direction plus debug info about the assistance.
func get_pass_direction_with_assistance(
	aim_direction: Vector2,
	pass_type: String,
	pass_power: float = 0.0
) -> Dictionary:

	var raw_direction := aim_direction.normalized()

	if raw_direction.length_squared() < 0.001:
		raw_direction = Vector2.RIGHT

	var result := {
		"direction": raw_direction,
		"assisted": false,
		"aim_error_degrees": 0.0,
		"assist_strength": 0.0,
		"target_distance": 0.0
	}

	if not is_instance_valid(teammate):
		return result

	var lead_target: Vector2

	if pass_type == "LOFTED":

		# A lofted pass is aimed where No. 10 will be when it lands.
		lead_target = ball.get_lofted_pass_target(
			teammate.global_position,
			teammate.velocity,
			pass_power
		)

	else:

		lead_target = ball.get_lead_pass_target(
			global_position,
			teammate.global_position,
			teammate.velocity,
			BALL_TOUCH_DISTANCE
		)

	var to_target := lead_target - global_position

	if to_target.length_squared() < 0.001:
		return result

	var target_direction := to_target.normalized()
	var aim_error := absf(raw_direction.angle_to(target_direction))
	var cone_radians := deg_to_rad(PASS_ASSIST_CONE_DEGREES)

	# Aiming far away from No. 10: no assist, pass into open space.
	if aim_error > cone_radians:
		return result

	# A through pass is played into the space just beyond No. 10.
	if pass_type == "THROUGH":

		lead_target = ball.clamp_to_pitch(
			lead_target + target_direction * THROUGH_PASS_AHEAD_DISTANCE
		)

		var through_offset := lead_target - global_position

		if through_offset.length_squared() < 0.001:
			return result

		target_direction = through_offset.normalized()

	var alignment := 1.0 - clampf(
		aim_error / cone_radians,
		0.0,
		1.0
	)

	var assist_strength := lerpf(
		PASS_ASSIST_EDGE_STRENGTH,
		PASS_ASSIST_CENTER_STRENGTH,
		alignment
	)

	var final_direction := raw_direction.rotated(
		raw_direction.angle_to(target_direction) * assist_strength
	).normalized()

	result["direction"] = final_direction
	result["assisted"] = true
	result["aim_error_degrees"] = rad_to_deg(aim_error)
	result["assist_strength"] = assist_strength
	result["target_distance"] = global_position.distance_to(lead_target)

	return result


# PASS ACCURACY WITH DEBUG

func calculate_pass_accuracy(
	pass_power: float,
	pass_type: String,
	target_distance: float
) -> float:

	var movement_ratio := clampf(
		current_movement_speed / SPRINT_SPEED,
		0.0,
		1.0
	)

	var movement_penalty := (
		movement_ratio * MAX_PASS_MOVEMENT_PENALTY
	)

	var pressure := get_pass_pressure()
	var pressure_penalty := pressure * MAX_PASS_PRESSURE_PENALTY

	var power_penalty := (
		clampf(pass_power, 0.0, 1.0) * MAX_PASS_POWER_PENALTY
	)

	var distance_ratio := clampf(
		(target_distance - PASS_DISTANCE_PENALTY_START)
		/ maxf(PASS_DISTANCE_PENALTY_FULL - PASS_DISTANCE_PENALTY_START, 1.0),
		0.0,
		1.0
	)

	var distance_penalty := distance_ratio * MAX_PASS_DISTANCE_PENALTY

	var type_penalty := 0.0

	if pass_type == "THROUGH":
		type_penalty = THROUGH_PASS_ACCURACY_PENALTY

	elif pass_type == "LOFTED":
		type_penalty = LOFTED_PASS_ACCURACY_PENALTY

	var accuracy := (
		1.0
		- movement_penalty
		- turn_accuracy_penalty
		- pressure_penalty
		- power_penalty
		- distance_penalty
		- type_penalty
	)

	accuracy = clampf(accuracy, MIN_PASS_ACCURACY, 1.0)

	print("--- PASS ACCURACY DEBUG ---")
	print("Pass type: ", pass_type)
	print("Movement speed: ", snappedf(current_movement_speed, 0.1))
	print("Pressure from opponent: ", snappedf(pressure * 100.0, 0.1), "%")
	print("Movement penalty: ", snappedf(movement_penalty * 100.0, 0.1), "%")
	print("Turn penalty: ", snappedf(turn_accuracy_penalty * 100.0, 0.1), "%")
	print("Pressure penalty: ", snappedf(pressure_penalty * 100.0, 0.1), "%")
	print("Power penalty: ", snappedf(power_penalty * 100.0, 0.1), "%")
	print("Distance penalty: ", snappedf(distance_penalty * 100.0, 0.1), "%")
	print("Pass-type penalty: ", snappedf(type_penalty * 100.0, 0.1), "%")
	print("Final pass accuracy: ", snappedf(accuracy * 100.0, 0.1), "%")

	return accuracy


# SHOT ACCURACY WITH DEBUG

func get_shot_pressure() -> float:

	var opponent_distance := get_nearest_red_distance(global_position)

	if opponent_distance == INF:
		return 0.0

	return clampf(
		(SHOT_PRESSURE_RADIUS - opponent_distance)
		/ SHOT_PRESSURE_RADIUS,
		0.0,
		1.0
	)


func get_goal_distance() -> float:

	return global_position.distance_to(OPPONENT_GOAL_CENTER)


func calculate_shot_accuracy(shot_power: float) -> float:

	var movement_ratio := clampf(
		current_movement_speed / SPRINT_SPEED,
		0.0,
		1.0
	)

	var movement_penalty := (
		movement_ratio * MAX_MOVEMENT_ACCURACY_PENALTY
	)

	var pressure := get_shot_pressure()
	var pressure_penalty := pressure * MAX_SHOT_PRESSURE_PENALTY

	var power_penalty := (
		clampf(shot_power, 0.0, 1.0) * MAX_SHOT_POWER_PENALTY
	)

	var goal_distance := get_goal_distance()

	# Finishing: a composed close-range shot is more accurate.
	var finishing_bonus := clampf(
		(CLOSE_RANGE_DISTANCE - goal_distance) / CLOSE_RANGE_DISTANCE,
		0.0,
		1.0
	) * MAX_FINISHING_BONUS

	# Long-range shots are harder to place.
	var range_ratio := clampf(
		(goal_distance - LONG_RANGE_START)
		/ maxf(LONG_RANGE_FULL - LONG_RANGE_START, 1.0),
		0.0,
		1.0
	)

	var long_range_penalty := range_ratio * MAX_LONG_RANGE_PENALTY

	var accuracy := (
		1.0
		+ finishing_bonus
		- movement_penalty
		- turn_accuracy_penalty
		- pressure_penalty
		- power_penalty
		- long_range_penalty
	)

	accuracy = clampf(accuracy, MIN_SHOT_ACCURACY, 1.0)

	print("--- SHOT ACCURACY DEBUG ---")
	print("Shot power: ", snappedf(clampf(shot_power, 0.0, 1.0) * 100.0, 0.1), "%")
	print("Movement speed: ", snappedf(current_movement_speed, 0.1))
	print("Movement ratio: ", snappedf(movement_ratio * 100.0, 0.1), "%")
	print("Distance to goal: ", snappedf(goal_distance, 0.1))
	print("Pressure from opponent: ", snappedf(pressure * 100.0, 0.1), "%")
	print("Movement penalty: ", snappedf(movement_penalty * 100.0, 0.1), "%")
	print("Turn penalty: ", snappedf(turn_accuracy_penalty * 100.0, 0.1), "%")
	print("Pressure penalty: ", snappedf(pressure_penalty * 100.0, 0.1), "%")
	print("Power penalty: ", snappedf(power_penalty * 100.0, 0.1), "%")
	print("Long-range penalty: ", snappedf(long_range_penalty * 100.0, 0.1), "%")
	print("Finishing bonus: ", snappedf(finishing_bonus * 100.0, 0.1), "%")
	print("Final accuracy: ", snappedf(accuracy * 100.0, 0.1), "%")

	return accuracy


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

func handle_tackling(delta: float) -> void:

	if tackle_active:
		update_standing_tackle(delta)
		return

	if intercept_active:
		update_intercept_lunge(delta)
		return

	if not tackle_button.consume_tackle():
		return

	if tackle_cooldown > 0.0:
		print("TACKLE FAILED: Still recovering.")
		return

	if has_possession:
		print("TACKLE FAILED: You already have possession.")
		return

	var carrying_red: CharacterBody2D = get_red_carrying_ball()

	# Nobody on the red team has the ball: the TACKLE button becomes
	# a short interception lunge toward the loose ball.
	if carrying_red == null:

		if bool(ball.get("is_possessed")):
			print("TACKLE FAILED: Opponent has no possession.")
			return

		start_intercept_lunge()
		return

	var to_opponent := carrying_red.global_position - global_position
	var distance := to_opponent.length()

	if distance > TACKLE_DISTANCE:
		print("TACKLE FAILED: Too far away.")
		return

	# Start a committed short lunge in the direction you are facing.
	tackle_active = true
	tackle_timer = TACKLE_LUNGE_TIME
	tackle_direction = facing_direction.normalized()
	tackle_target = carrying_red

	if tackle_direction.length_squared() < 0.001:
		tackle_direction = Vector2.RIGHT

	# Good timing: pressing the tackle when already close.
	tackle_timing_bonus = 0.0

	if distance <= PERFECT_TIMING_DISTANCE:
		tackle_timing_bonus = PERFECT_TIMING_BONUS

	print(
		"TACKLE STARTED: distance ",
		snappedf(distance, 0.1),
		" px, timing bonus ",
		snappedf(tackle_timing_bonus * 100.0, 0.1),
		"%"
	)


func update_standing_tackle(delta: float) -> void:

	tackle_timer -= delta

	if (
		not is_instance_valid(tackle_target)
		or ball.get("possessor") != tackle_target
	):
		finish_tackle(false, "Opponent no longer has the ball")
		return

	var to_opponent := tackle_target.global_position - global_position
	var distance := to_opponent.length()

	if distance <= TACKLE_CONTACT_DISTANCE:

		if distance < 0.001:
			return

		resolve_tackle_contact(distance, to_opponent)
		return

	if tackle_timer <= 0.0:
		finish_tackle(false, "Opponent got away")


func resolve_tackle_contact(
	distance: float,
	to_opponent: Vector2
) -> void:

	var target_direction := to_opponent.normalized()
	var facing_dot := tackle_direction.dot(target_direction)

	var angle_chance := 0.0
	var angle_name := "FRONT"

	if facing_dot >= 0.5:
		angle_chance = FRONT_SUCCESS_CHANCE

	elif facing_dot >= -0.2:
		angle_chance = SIDE_SUCCESS_CHANCE
		angle_name = "SIDE"

	else:
		angle_chance = BEHIND_SUCCESS_CHANCE
		angle_name = "BEHIND"

	# Closer contact is cleaner than a toe-poke at full stretch.
	var distance_factor := clampf(
		(TACKLE_CONTACT_DISTANCE - distance)
		/ maxf(TACKLE_CONTACT_DISTANCE - BEST_TACKLE_DISTANCE, 1.0),
		0.60,
		1.0
	)

	# Closing on the ball carrier quickly is rewarded.
	var carrier_velocity := Vector2.ZERO

	if is_instance_valid(tackle_target):
		carrier_velocity = tackle_target.velocity

	var relative_velocity: Vector2 = velocity - carrier_velocity
	var closing_speed := maxf(
		relative_velocity.dot(target_direction),
		0.0
	)

	var closing_bonus := (
		clampf(closing_speed / SPRINT_SPEED, 0.0, 1.0)
		* MAX_CLOSING_BONUS
	)

	var success_chance := (
		angle_chance * distance_factor
		+ closing_bonus
		+ tackle_timing_bonus
	)

	success_chance = clampf(
		success_chance,
		MIN_TACKLE_CHANCE,
		MAX_TACKLE_CHANCE
	)

	print("--- STANDING TACKLE ---")
	print("Angle: ", angle_name, " (", snappedf(facing_dot, 0.01), ")")
	print("Contact distance: ", snappedf(distance, 0.1), " px")
	print("Closing speed: ", snappedf(closing_speed, 0.1))
	print("Timing bonus: ", snappedf(tackle_timing_bonus * 100.0, 0.1), "%")
	print("Success chance: ", snappedf(success_chance * 100.0, 0.1), "%")

	if randf() > success_chance:
		finish_tackle(false, "Opponent resisted")
		return

	has_possession = ball.transfer_possession(
		self,
		tackle_direction,
		velocity,
		first_touch_control
	)

	if has_possession:

		ball.follow_player(
			global_position,
			tackle_direction
		)

		finish_tackle(true, "Won the ball")


func finish_tackle(won: bool, reason: String) -> void:

	tackle_active = false
	tackle_timer = 0.0
	tackle_target = null

	if won:
		tackle_cooldown = TACKLE_COOLDOWN
		print("SUCCESSFUL TACKLE! No. 8 won possession.")
	else:
		tackle_cooldown = FAILED_TACKLE_COOLDOWN
		print("TACKLE FAILED: ", reason)


# INTERCEPTION LUNGE (loose ball, nobody has possession)

func start_intercept_lunge() -> void:

	var ball_height: float = ball.get("height")

	if ball_height > 0.0:
		print("TACKLE FAILED: Ball is in the air.")
		return

	var ball_position: Vector2 = ball.global_position
	var ball_distance := global_position.distance_to(ball_position)

	if ball_distance > INTERCEPT_START_DISTANCE:
		print("TACKLE FAILED: Ball is too far away to intercept.")
		return

	# Aim at where the rolling ball will be when the lunge arrives.
	var target: Vector2 = ball.get_loose_ball_target(
		global_position,
		INTERCEPT_LUNGE_SPEED,
		INTERCEPT_LUNGE_TIME
	)

	var to_target := target - global_position

	if to_target.length_squared() > 0.001:

		intercept_direction = to_target.normalized()

	else:

		intercept_direction = facing_direction.normalized()

		if intercept_direction.length_squared() < 0.001:
			intercept_direction = Vector2.RIGHT

	intercept_active = true
	intercept_timer = INTERCEPT_LUNGE_TIME

	print(
		"INTERCEPT LUNGE STARTED: ball distance ",
		snappedf(ball_distance, 0.1),
		" px"
	)


func update_intercept_lunge(delta: float) -> void:

	intercept_timer -= delta

	if ball.get("possessor") == self:
		has_possession = true
		finish_intercept_lunge(true, "Collected the ball")
		return

	if ball.get("possessor") != null:
		finish_intercept_lunge(false, "Ball was taken")
		return

	if intercept_timer <= 0.0:
		finish_intercept_lunge(false, "Ball got away")


func finish_intercept_lunge(won: bool, reason: String) -> void:

	intercept_active = false
	intercept_timer = 0.0

	if won:
		tackle_cooldown = TACKLE_COOLDOWN
		print("INTERCEPTION SUCCESSFUL! No. 8 collected the loose ball.")
	else:
		tackle_cooldown = FAILED_TACKLE_COOLDOWN
		print("INTERCEPT FAILED: ", reason)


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
			var accuracy := calculate_shot_accuracy(power)

			var shot_direction := get_shooting_direction()

			ball.release_ball(
				shot_direction,
				power,
				accuracy
			)

			print("SHOT ACCURACY: ", snappedf(accuracy * 100.0, 0.1), "%")
			print("SHOT DIRECTION: ", shot_direction)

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

		var pass_type := "NORMAL"

		if pass_button.is_lofted_pass:
			pass_type = "LOFTED"

		elif pass_button.is_through_pass:
			pass_type = "THROUGH"

		var aim_direction := get_passing_direction()

		var pass_info: Dictionary = get_pass_direction_with_assistance(
			aim_direction,
			pass_type,
			power
		)

		var pass_direction: Vector2 = pass_info["direction"]
		var target_distance: float = pass_info["target_distance"]
		var assisted: bool = pass_info["assisted"]
		var aim_error: float = pass_info["aim_error_degrees"]
		var assist_strength: float = pass_info["assist_strength"]

		if assisted:

			print(
				"Pass assistance: ON — aiming at No. 10 (",
				snappedf(aim_error, 0.1),
				"° off, correction ",
				snappedf(assist_strength * 100.0, 0.1),
				"%)"
			)

		else:

			print("Pass assistance: OFF — passing into open space")

		var accuracy_distance := target_distance

		if pass_type == "LOFTED":

			# The hold time decides how far a lofted pass goes.
			accuracy_distance = float(
				ball.get_lofted_landing_distance(power)
			)

		var accuracy := calculate_pass_accuracy(
			power,
			pass_type,
			accuracy_distance
		)

		if pass_type == "LOFTED":

			ball.lofted_pass(
				pass_direction,
				power,
				accuracy
			)

		elif pass_type == "THROUGH":

			ball.through_pass(
				pass_direction,
				power,
				accuracy
			)

		else:

			ball.pass_ball(
				pass_direction,
				power,
				accuracy
			)

		has_possession = false
		receive_lockout = RECEIVE_LOCKOUT

	pass_button.reset_gesture()


# APPEARANCE

func _draw() -> void:

	PLAYER_VISUAL.draw_player(
		self,
		PLAYER_COLOR,
		PLAYER_ACCENT_COLOR,
		8,
		facing_direction,
		velocity.length(),
		SELECTION_RING_COLOR,
		true,
		is_sprinting
	)

	if is_charging_shot:

		var shot_ratio := clampf(
			shot_charge / MAX_CHARGE_TIME,
			0.0,
			1.0
		)
		var shot_bar_color := Color("#22C55E")

		if shot_ratio >= 0.7:
			shot_bar_color = Color("#EF4444")
		elif shot_ratio >= 0.4:
			shot_bar_color = Color("#FACC15")

		draw_power_gauge(
			shot_ratio,
			-PLAYER_RADIUS - 34.0,
			shot_bar_color
		)

	if has_possession and pass_button.is_pressed:

		var pass_ratio := clampf(
			pass_button.charge_time / pass_button.MAX_CHARGE_TIME,
			0.0,
			1.0
		)
		var pass_bar_color := Color("#38BDF8")

		if bool(pass_button.is_lofted_pass):
			pass_bar_color = Color("#A78BFA")
		elif bool(pass_button.is_through_pass):
			pass_bar_color = Color("#FBBF24")

		draw_power_gauge(
			pass_ratio,
			-PLAYER_RADIUS - 50.0,
			pass_bar_color
		)


func draw_power_gauge(
	charge_ratio: float,
	vertical_position: float,
	fill_color: Color
) -> void:

	var gauge_width := 62.0
	var gauge_height := 10.0

	charge_ratio = clampf(charge_ratio, 0.0, 1.0)

	var gauge_rect := Rect2(
		Vector2(-gauge_width / 2.0, vertical_position),
		Vector2(gauge_width, gauge_height)
	)

	# Soft glow behind the bar as the power gets high.
	if charge_ratio >= 0.65:
		draw_style_box(
			make_hud_style(
				Color(fill_color.r, fill_color.g, fill_color.b, 0.28),
				8
			),
			gauge_rect.grow(3.5)
		)

	# Rounded dark track with a thin light border.
	draw_style_box(
		make_hud_style(
			Color(0.035, 0.055, 0.10, 0.92),
			5,
			Color(1.0, 1.0, 1.0, 0.22),
			1
		),
		gauge_rect
	)

	if charge_ratio <= 0.0:
		return

	# Rounded fill, inset so the dark track frames it.
	var fill_width := (gauge_width - 4.0) * charge_ratio

	if fill_width < 4.0:
		fill_width = 4.0

	var fill_rect := Rect2(
		gauge_rect.position + Vector2(2.0, 2.0),
		Vector2(fill_width, gauge_height - 4.0)
	)

	draw_style_box(make_hud_style(fill_color, 3), fill_rect)

	# Glossy highlight along the top of the fill.
	if fill_width > 8.0:
		draw_style_box(
			make_hud_style(Color(1.0, 1.0, 1.0, 0.32), 2),
			Rect2(
				fill_rect.position + Vector2(2.0, 1.0),
				Vector2(fill_width - 4.0, 1.4)
			)
		)

extends CharacterBody3D

signal interact_requested
signal flare_requested
signal battery_empty

const FLASHLIGHT_CAPACITY := 120.0
const STARTING_BATTERY := 75.0
var battery_remaining := STARTING_BATTERY
var battery_depleted := false
var flashlight_on := true

const WALK := 2.2
const RUN := 3.8
const JUMP_SPEED := 4.5
const GRAVITY := 9.8
const SENSITIVITY := 0.0022

var camera := Camera3D.new()
var flashlight := SpotLight3D.new()
var ray := RayCast3D.new()
var step_time := 0.0
var jump_was_down := false

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)

	camera.position.y = 1.6
	camera.fov = 70.0
	add_child(camera)

	flashlight.position = Vector3(0.2, -0.2, 0.0)
	flashlight.spot_range = 14.0
	flashlight.spot_angle = 30.0
	flashlight.light_energy = 4.0
	flashlight.light_color = Color(1.0, 0.96, 0.86)
	flashlight.shadow_enabled = true
	flashlight.visible = flashlight_on
	camera.add_child(flashlight)

	ray.target_position = Vector3(0, 0, -2.0)
	camera.add_child(ray)
	ray.add_exception(self)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * SENSITIVITY)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * SENSITIVITY, -1.4, 1.4)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F:
			if battery_depleted or battery_remaining <= 0.0:
				battery_empty.emit()
			else:
				flashlight_on = not flashlight_on
				flashlight.visible = flashlight_on
		elif event.physical_keycode == KEY_E:
			var door := looking_at_door()
			if door:
				door.toggle()
			else:
				interact_requested.emit()
		elif event.physical_keycode == KEY_G:
			flare_requested.emit()

func add_battery(seconds: float) -> void:
	battery_remaining = minf(FLASHLIGHT_CAPACITY, battery_remaining + seconds)
	battery_depleted = false
	flashlight_on = true
	flashlight.visible = true

func looking_at_door() -> Node:
	if ray.is_colliding():
		var body := ray.get_collider() as Node
		if body and body.has_meta("door"):
			return body.get_meta("door")
	return null

func _physics_process(delta: float) -> void:
	if flashlight_on and not battery_depleted:
		battery_remaining = maxf(0.0, battery_remaining - delta)
		if battery_remaining <= 0.0:
			battery_depleted = true
			flashlight_on = false
			flashlight.visible = false
			battery_empty.emit()
	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var direction := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := RUN if Input.is_physical_key_pressed(KEY_SHIFT) else WALK
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	# Pulo com detecção de pressionamento: segurar Espaço não faz o personagem pular sozinho.
	var jump_down := Input.is_physical_key_pressed(KEY_SPACE)
	if jump_down and not jump_was_down and is_on_floor():
		velocity.y = JUMP_SPEED
	jump_was_down = jump_down

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = maxf(velocity.y, 0.0)
	move_and_slide()

	# balanço da cabeça ao andar
	if direction != Vector3.ZERO:
		step_time += delta * speed * 3.0
	camera.position.y = 1.6 + sin(step_time) * 0.03

extends Node3D

const Player := preload("res://player.gd")
const Door := preload("res://door.gd")
const GlassRoom := preload("res://glass_room.gd")
const MazeRoom := preload("res://maze_room.gd")
const MAZE_POSITION := Vector3(0, 0, 60)
const WaterRoom := preload("res://water_room.gd")
const GLASS_POSITION := Vector3(-60, 0, 0)
const WATER_POSITION := Vector3(60, 0, 0)

var glass_room: Node3D
var water_room: Node3D
var fade := ColorRect.new()
var status := Label.new()
var message := Label.new()
var message_time := 0.0
var water_status := Label.new()
var exit_door: Node3D
var glass_done := false
var water_done := false
var maze_done := false
var maze_room: Node3D
var finished := false

var world := Node3D.new()
var player: CharacterBody3D
var prompt := Label.new()
var pause_label := Label.new()
var red_light := OmniLight3D.new()
var corridor_lights: Array[OmniLight3D] = []
var ambient_playback: AudioStreamGeneratorPlayback
var ambient_phase := 0.0
var time := 0.0
var world_environment: WorldEnvironment
var battery_label := Label.new()
var power_flicker_countdown := 3.0
var power_flicker_time := 0.0
var power_flicker_phase := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	build_environment()
	build_corridor()

	player = Player.new()
	player.position = Vector3(0, 0.05, -0.8)
	world.add_child(player)

	glass_room = GlassRoom.new()
	glass_room.position = GLASS_POSITION
	glass_room.player = player
	world.add_child(glass_room)
	glass_room.build(self)
	glass_room.fell.connect(show_message.bind("Você caiu. Lembre o caminho."))
	glass_room.completed.connect(on_glass_completed)
	glass_room.sliced.connect(show_message.bind("A FOICE TE ACERTOU! Espere ela passar."))

	water_room = WaterRoom.new()
	water_room.position = WATER_POSITION
	water_room.player = player
	world.add_child(water_room)
	water_room.build(self)
	water_room.connect("completed", Callable(self, "on_water_completed"))

	maze_room = MazeRoom.new()
	maze_room.position = MAZE_POSITION
	maze_room.player = player
	world.add_child(maze_room)
	maze_room.build(self)
	maze_room.completed.connect(on_maze_completed)
	maze_room.notice.connect(show_message)

	player.connect("battery_empty", func(): show_message("A LANTERNA APAGOU! Encontre pilhas para voltar a enxergar."))
	# Pilhas ficam em pontos de exploração das três áreas; são coletadas ao tocar nelas.
	create_battery_pickup(world, Vector3(0.0, 0.35, -11.4), 60.0)
	create_battery_pickup(glass_room, Vector3(-1.65, 0.28, 2.0), 60.0)
	create_battery_pickup(glass_room, Vector3(1.65, 0.28, -24.7), 60.0)
	create_battery_pickup(glass_room, Vector3(19.0, 0.28, -23.0), 60.0)
	create_battery_pickup(water_room, Vector3(2.45, 1.0, 1.0), 60.0)
	create_battery_pickup(water_room, Vector3(-5.0, -0.62, -13.0), 60.0)
	create_battery_pickup(water_room, Vector3(5.0, -0.62, -54.0), 60.0)

	var back := build_door(Vector3(21.6, 0, -24.75), -PI / 2, false, glass_room)
	back.title = "Voltar ao corredor"
	back.action = travel.bind(back, Vector3(0, 0.05, -3.5), -PI / 2)

	build_interface()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.5)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.015, 0.018, 0.025)
	env.fog_density = 0.07
	world_environment = WorldEnvironment.new()
	world_environment.environment = env
	world.add_child(world_environment)

	red_light.position = Vector3(0, 2.6, -13.2)
	red_light.light_color = Color(1.0, 0.08, 0.04)
	red_light.omni_range = 6.0
	world.add_child(red_light)

	# Ambiência procedural: um zumbido grave e discreto, sem depender de arquivos externos.
	var ambient_stream := AudioStreamGenerator.new()
	ambient_stream.mix_rate = 22050
	ambient_stream.buffer_length = 0.5
	var ambient_player := AudioStreamPlayer.new()
	ambient_player.stream = ambient_stream
	ambient_player.volume_db = -25.0
	world.add_child(ambient_player)
	ambient_player.play()
	ambient_playback = ambient_player.get_stream_playback() as AudioStreamGeneratorPlayback

func material(texture: String, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://texturas/" + texture + ".png")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = 0.75
	var normal_path := "res://texturas/" + texture + "_normal.jpg"
	if ResourceLoader.exists(normal_path):
		m.normal_enabled = true
		m.normal_texture = load(normal_path)
		m.roughness = 1.0
		m.roughness_texture = load("res://texturas/" + texture + "_rough.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if texture == "papel":
		m.albedo_color = Color(0.5, 0.52, 0.42) # escurece e envelhece a parede
	if texture == "porta":
		m.uv1_world_triplanar = false # a textura acompanha a porta quando ela gira
	return m

func flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m

func box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, solid := true) -> StaticBody3D:
	var mesh := MeshInstance3D.new()
	var shape_mesh := BoxMesh.new()
	shape_mesh.size = size
	mesh.mesh = shape_mesh
	mesh.material_override = mat
	mesh.position = pos
	parent.add_child(mesh)
	if not solid:
		return null
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	mesh.add_child(body)
	return body

func build_corridor() -> void:
	var floor_mat := material("piso", 0.8)
	var wall_mat := material("papel", 0.4)
	var wood_mat := material("lambri", 1.0)
	var ceiling_mat := material("teto", 0.5)
	var trim := flat(Color(0.07, 0.045, 0.03))

	box(world, Vector3(0, -0.1, -7), Vector3(2.8, 0.2, 14.4), floor_mat)
	box(world, Vector3(0, 3.0, -7), Vector3(2.8, 0.2, 14.4), ceiling_mat)
	for side in [-1.0, 1.0]:
		box(world, Vector3(side * 1.4, 0.5, -7), Vector3(0.2, 1.0, 14.4), wood_mat)
		box(world, Vector3(side * 1.4, 1.95, -7), Vector3(0.2, 1.9, 14.4), wall_mat)
		box(world, Vector3(side * 1.29, 1.02, -7), Vector3(0.04, 0.07, 14.0), trim, false)
		box(world, Vector3(side * 1.29, 0.07, -7), Vector3(0.04, 0.14, 14.0), trim, false)
	for z in [-14.1, 0.1]:
		box(world, Vector3(0, 0.5, z), Vector3(2.6, 1.0, 0.2), wood_mat)
		box(world, Vector3(0, 1.95, z), Vector3(2.6, 1.9, 0.2), wall_mat)
	for z in [-2.5, -5.0, -7.5, -10.0, -12.5]:
		box(world, Vector3(0, 2.86, z), Vector3(2.6, 0.1, 0.16), trim, false)

	var glass := build_door(Vector3(-1.24, 0, -3.5), PI / 2, false, world)
	glass.title = "Porta do Vidro"
	glass.action = travel.bind(glass, GLASS_POSITION + GlassRoom.START, 0.0)
	var water_door := build_door(Vector3(1.24, 0, -6.0), -PI / 2, true, world)
	water_door.title = "Porta da Água"
	water_door.action = travel.bind(water_door, WATER_POSITION + WaterRoom.START, 0.0)
	var maze_door := build_door(Vector3(-1.24, 0, -9.0), PI / 2, false, world)
	maze_door.title = "Porta do Labirinto"
	maze_door.action = travel.bind(maze_door, MAZE_POSITION + MazeRoom.START, 0.0)
	exit_door = build_door(Vector3(0, 0, -13.94), 0.0, false, world)
	exit_door.title = "Saída"
	exit_door.locked = true

	# Luzes frias e isoladas sobre cada porta do corredor.
	add_door_light(Vector3(-1.12, 2.68, -3.5))
	add_door_light(Vector3(1.12, 2.68, -6.0))
	add_door_light(Vector3(-1.12, 2.68, -9.0))
	add_door_light(Vector3(0.0, 2.68, -13.94))

func add_door_light(pos: Vector3) -> void:
	var fixture := flat(Color(0.72, 0.78, 0.9))
	fixture.emission_enabled = true
	fixture.emission = Color(0.48, 0.58, 0.82)
	fixture.emission_energy_multiplier = 1.4
	box(world, pos + Vector3(0, 0.12, 0), Vector3(0.38, 0.07, 0.2), fixture, false)

	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.light_color = Color(0.66, 0.74, 1.0)
	lamp.light_energy = 1.05
	lamp.omni_range = 3.8
	world.add_child(lamp)
	corridor_lights.append(lamp)

# A frente da porta fica no eixo +Z do nó.
func build_door(pos: Vector3, angle: float, ajar: bool, parent: Node3D) -> Node3D:
	var frame := Node3D.new()
	frame.position = pos
	frame.rotation.y = angle
	parent.add_child(frame)

	var trim := flat(Color(0.08, 0.05, 0.035))
	box(frame, Vector3(0, 1.1, -0.035), Vector3(1.0, 2.2, 0.01), flat(Color.BLACK), false)
	box(frame, Vector3(-0.56, 1.15, 0), Vector3(0.12, 2.3, 0.1), trim, false)
	box(frame, Vector3(0.56, 1.15, 0), Vector3(0.12, 2.3, 0.1), trim, false)
	box(frame, Vector3(0, 2.26, 0), Vector3(1.24, 0.12, 0.1), trim, false)

	var hinge := Door.new()
	hinge.position = Vector3(-0.5, 0, 0.01)
	frame.add_child(hinge)
	var body := box(hinge, Vector3(0.5, 1.1, 0), Vector3(0.99, 2.19, 0.06), material("porta", 1.0))
	body.set_meta("door", hinge)

	var gold := flat(Color(0.7, 0.55, 0.25))
	gold.metallic = 0.8
	gold.roughness = 0.35
	box(hinge, Vector3(0.88, 1.05, 0.06), Vector3(0.07, 0.07, 0.07), gold, false)

	if ajar:
		hinge.rotation.y = -0.3
	return hinge

func create_battery_pickup(parent: Node3D, pos: Vector3, charge_seconds: float) -> void:
	var pickup := Area3D.new()
	pickup.position = pos
	pickup.collision_layer = 0
	pickup.collision_mask = 1
	pickup.monitoring = true
	var trigger := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.85
	trigger.shape = sphere
	pickup.add_child(trigger)

	var battery_material := flat(Color(0.55, 0.82, 0.32))
	battery_material.metallic = 0.55
	battery_material.roughness = 0.3
	battery_material.emission_enabled = true
	battery_material.emission = Color(0.22, 0.62, 0.08)
	battery_material.emission_energy_multiplier = 1.25
	var cell := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.17
	cylinder.bottom_radius = 0.17
	cylinder.height = 0.48
	cell.mesh = cylinder
	cell.material_override = battery_material
	pickup.add_child(cell)
	var cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(0.13, 0.07, 0.13)
	cap.mesh = cap_mesh
	cap.position.y = 0.27
	cap.material_override = flat(Color(0.72, 0.75, 0.68))
	pickup.add_child(cap)
	parent.add_child(pickup)
	pickup.body_entered.connect(_on_battery_pickup.bind(pickup, charge_seconds))

func _on_battery_pickup(body: Node3D, pickup: Area3D, charge_seconds: float) -> void:
	if body != player or not is_instance_valid(pickup):
		return
	player.call("add_battery", charge_seconds)
	pickup.queue_free()
	show_message("PILHA COLETADA! Lanterna recarregada.")

func build_interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	for label in [prompt, pause_label]:
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(label)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	prompt.offset_bottom = -60
	pause_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pause_label.text = "PAUSADO\nClique para continuar"
	pause_label.visible = false

	status.position = Vector2(24, 20)
	status.text = "Desafios concluídos: 0/3"
	layer.add_child(status)
	battery_label.position = Vector2(24, 48)
	battery_label.add_theme_color_override("font_color", Color(0.78, 0.9, 0.65))
	layer.add_child(battery_label)
	water_status.position = Vector2(24, 76)
	water_status.visible = false
	layer.add_child(water_status)
	message.set_anchors_preset(Control.PRESET_FULL_RECT)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.offset_top = 120
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_font_size_override("font_size", 26)
	layer.add_child(message)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color.BLACK
	fade.modulate.a = 0.0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	add_camera_effect()

# Granulado e bordas escuras, atrás dos textos da tela.
func add_camera_effect() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	float edge = smoothstep(0.35, 0.8, distance(UV, vec2(0.5)));
	float grain = fract(sin(dot(FRAGCOORD.xy + fract(TIME) * vec2(371.0, 173.0), vec2(12.9898, 78.233))) * 43758.5453);
	COLOR = vec4(vec3(grain) * (1.0 - edge) * 0.6, max(edge * 0.75, 0.045));
}
"""
	var material_effect := ShaderMaterial.new()
	material_effect.shader = shader
	var effect := ColorRect.new()
	effect.set_anchors_preset(Control.PRESET_FULL_RECT)
	effect.material = material_effect
	effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var effect_layer := CanvasLayer.new()
	effect_layer.layer = 0
	add_child(effect_layer)
	effect_layer.add_child(effect)

func travel(door: Node, target: Vector3, yaw: float) -> void:
	var tween := world.create_tween()
	tween.tween_property(fade, "modulate:a", 1.0, 0.4)
	tween.tween_callback(func():
		door.close_now()
		player.velocity = Vector3.ZERO
		player.global_position = target
		player.rotation.y = yaw
		player.camera.rotation.x = 0.0)
	tween.tween_property(fade, "modulate:a", 0.0, 0.4)

func show_message(text: String) -> void:
	message.text = text
	message_time = 3.5

func on_glass_completed() -> void:
	glass_done = true
	update_progress("Desafio do Vidro concluído!")

func on_water_completed() -> void:
	water_done = true
	update_progress("Sala Inundada concluída!")

func on_maze_completed() -> void:
	maze_done = true
	update_progress("Labirinto concluído!")

# A saída só abre com os três desafios concluídos.
func update_progress(text: String) -> void:
	var total := int(glass_done) + int(water_done) + int(maze_done)
	status.text = "Desafios concluídos: %d/3" % total
	if total == 3:
		exit_door.set("locked", false)
		exit_door.set("action", finish_game)
		text += " A saída no corredor está aberta!"
	show_message(text)

func finish_game() -> void:
	var tween := world.create_tween()
	tween.tween_property(fade, "modulate:a", 1.0, 1.5)
	tween.tween_callback(func():
		finished = true
		set_paused(true)
		pause_label.text = "VOCÊ ESCAPOU!\nClique para jogar de novo"
		pause_label.move_to_front())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		set_paused(true)
	elif event is InputEventMouseButton and event.pressed and get_tree().paused:
		if finished:
			get_tree().paused = false
			get_tree().reload_current_scene()
		else:
			set_paused(false)

func set_paused(value: bool) -> void:
	get_tree().paused = value
	pause_label.visible = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED

func update_ambience() -> void:
	if ambient_playback == null:
		return
	var frames := ambient_playback.get_frames_available()
	for i in range(frames):
		var t := ambient_phase / 22050.0
		var swell := 0.7 + sin(t * 0.19) * 0.3
		var hum := (sin(TAU * 47.0 * t) * 0.012 + sin(TAU * 61.0 * t) * 0.006) * swell
		ambient_playback.push_frame(Vector2(hum, hum))
		ambient_phase += 1.0

func _process(delta: float) -> void:
	if get_tree().paused:
		prompt.text = ""
		return
	time += delta
	var power_out := player != null and bool(player.get("battery_depleted"))
	if world_environment and world_environment.environment:
		world_environment.environment.ambient_light_energy = 0.012 if power_out else 0.12
	if power_out:
		if power_flicker_time <= 0.0:
			power_flicker_countdown -= delta
			if power_flicker_countdown <= 0.0:
				power_flicker_time = randf_range(0.22, 0.48)
				power_flicker_countdown = randf_range(3.5, 6.0)
				power_flicker_phase = 0.0
		else:
			power_flicker_time -= delta
			power_flicker_phase += delta
		var corridor_pulse := 1.15 if power_flicker_time > 0.0 and int(power_flicker_phase * 28.0) % 2 == 0 else 0.012
		red_light.light_energy = corridor_pulse * 0.65
		for lamp in corridor_lights:
			lamp.light_energy = corridor_pulse
	else:
		red_light.light_energy = 1.4 + sin(time * 11.0) * sin(time * 2.7) * 0.5
		for i in range(corridor_lights.size()):
			var lamp := corridor_lights[i]
			lamp.light_energy = 0.92 + sin(time * (1.7 + i * 0.23) + i) * 0.08
	if player:
		if bool(player.get("battery_depleted")):
			battery_label.text = "Lanterna: SEM PILHA  ·  [F] sem carga"
			battery_label.add_theme_color_override("font_color", Color(1.0, 0.32, 0.24))
		else:
			var battery_seconds := int(float(player.get("battery_remaining")))
			battery_label.text = "Lanterna: %02d:%02d" % [floori(float(battery_seconds) / 60.0), battery_seconds % 60]
			battery_label.add_theme_color_override("font_color", Color(0.78, 0.9, 0.65))
	update_ambience()
	message_time -= delta
	message.visible = message_time > 0.0
	var water_local := water_room.to_local(player.global_position)
	var inside_water_room := absf(water_local.x) < 19.5 and water_local.z > -65.0 and water_local.z < 7.0
	water_status.visible = inside_water_room
	if not inside_water_room:
		var door: Node = player.looking_at_door()
		prompt.text = door.prompt_text() if door else "WASD andar  ·  Shift correr  ·  Espaço pular  ·  F lanterna  ·  ESC pausar"

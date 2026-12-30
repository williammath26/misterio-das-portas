extends Node3D

const START := Vector3(0, 0.05, 2.0)

var room_lights: Array[OmniLight3D] = []
var flicker_timer := 0.0
var flicker_duration := 0.0
var ambience_player: AudioStreamPlayer
var ambience_playback: AudioStreamGeneratorPlayback
var audio_phase := 0.0
var time := 0.0
var droplets: Array[MeshInstance3D] = []
var droplet_origins: Array[Vector3] = []
var droplet_speeds: Array[float] = []

func build(main: Node) -> void:
	var floor_mat: Material = main.material("piso", 0.65)
	var wall_mat: Material = main.material("papel", 0.55)
	var dark_metal := make_material(Color(0.055, 0.075, 0.085), 0.78, 0.62)
	var concrete := make_material(Color(0.12, 0.15, 0.17), 0.92, 0.0)

	# Câmara retangular: o vão de entrada permanece aberto para a porta.
	main.box(self, Vector3(0, -0.12, -4.4), Vector3(4.2, 0.24, 14.4), floor_mat)
	main.box(self, Vector3(0, 3.05, -4.4), Vector3(4.2, 0.2, 14.4), concrete)
	for side in [-1.0, 1.0]:
		main.box(self, Vector3(side * 2.05, 1.5, -4.4), Vector3(0.2, 3.0, 14.4), wall_mat)
		# Tubulações laterais antigas.
		make_pipe(Vector3(side * 1.82, 2.55, -4.4), Vector3(0.09, 0.09, 13.2), dark_metal)
		make_pipe(Vector3(side * 1.82, 0.48, -7.0), Vector3(0.07, 0.07, 7.8), dark_metal)
	# Parede do fundo e moldura superior da entrada.
	main.box(self, Vector3(0, 1.5, -11.6), Vector3(4.2, 3.0, 0.2), wall_mat)
	main.box(self, Vector3(-1.55, 1.5, 2.8), Vector3(1.1, 3.0, 0.2), wall_mat)
	main.box(self, Vector3(1.55, 1.5, 2.8), Vector3(1.1, 3.0, 0.2), wall_mat)
	main.box(self, Vector3(0, 2.78, 2.8), Vector3(2.0, 0.44, 0.2), wall_mat)

	# Água rasa, translúcida e animada, com ondulações suaves.
	var water_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.95, 13.9)
	water_mesh.mesh = plane
	water_mesh.position = Vector3(0, 0.035, -4.4)
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
void fragment() {
	vec2 uv = UV;
	float wave_a = sin(uv.x * 34.0 + TIME * 1.2) * 0.025;
	float wave_b = sin(uv.y * 27.0 - TIME * 0.85) * 0.025;
	float ripple = sin((uv.x + uv.y) * 72.0 - TIME * 2.0) * 0.018;
	float sheen = 0.5 + wave_a + wave_b + ripple;
	ALBEDO = mix(vec3(0.018, 0.055, 0.067), vec3(0.075, 0.14, 0.16), sheen);
	METALLIC = 0.28;
	ROUGHNESS = 0.19;
	ALPHA = 0.78;
	EMISSION = vec3(0.008, 0.025, 0.03);
}
"""
	var water_material := ShaderMaterial.new()
	water_material.shader = water_shader
	water_mesh.material_override = water_material
	add_child(water_mesh)

	# Faixas de luz fria refletidas na água.
	for z in [-1.2, -5.2, -9.2]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 2.72, z)
		lamp.light_color = Color(0.55, 0.72, 0.82)
		lamp.light_energy = 1.15
		lamp.omni_range = 5.8
		lamp.shadow_enabled = true
		add_child(lamp)
		room_lights.append(lamp)
		var fixture := make_material(Color(0.55, 0.68, 0.75), 0.4, 0.0)
		fixture.emission_enabled = true
		fixture.emission = Color(0.35, 0.55, 0.68)
		fixture.emission_energy_multiplier = 1.6
		main.box(self, Vector3(0, 2.88, z), Vector3(0.72, 0.08, 0.22), fixture, false)

	# Uma luz de emergência fraca no fundo cria profundidade.
	var emergency := OmniLight3D.new()
	emergency.position = Vector3(0, 1.8, -10.9)
	emergency.light_color = Color(0.25, 0.48, 0.52)
	emergency.light_energy = 0.65
	emergency.omni_range = 4.2
	add_child(emergency)

	# Goteiras visíveis sob as tubulações.
	for origin in [Vector3(-1.3, 2.25, -2.0), Vector3(1.25, 2.2, -6.3), Vector3(-0.8, 2.15, -9.0)]:
		var drop := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.025
		sphere.height = 0.07
		drop.mesh = sphere
		drop.material_override = make_material(Color(0.28, 0.55, 0.65), 0.08, 0.15)
		add_child(drop)
		droplets.append(drop)
		droplet_origins.append(origin)
		droplet_speeds.append(randf_range(0.65, 1.05))
		drop.position = origin

	build_ambience()

	var back: Node3D = main.build_door(Vector3(0, 0, -10.1), 0.0, false, self)
	back.set("title", "Voltar ao corredor")
	back.set("action", main.travel.bind(back, Vector3(0, 0.05, -6.0), -PI / 2.0))

func make_material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat

func make_pipe(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = size.x * 0.5
	cylinder.bottom_radius = size.x * 0.5
	cylinder.height = size.z
	mesh.mesh = cylinder
	mesh.material_override = mat
	mesh.position = pos
	mesh.rotation.x = PI / 2.0
	add_child(mesh)

func build_ambience() -> void:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.5
	ambience_player = AudioStreamPlayer.new()
	ambience_player.stream = stream
	ambience_player.volume_db = -19.0
	add_child(ambience_player)
	ambience_player.play()
	ambience_playback = ambience_player.get_stream_playback() as AudioStreamGeneratorPlayback

func update_ambience() -> void:
	if ambience_playback == null:
		return
	var frames := ambience_playback.get_frames_available()
	for i in range(frames):
		var t := audio_phase / 22050.0
		var low := sin(TAU * 38.0 * t) * 0.018
		var pipe := sin(TAU * 73.0 * t + sin(t * 0.7)) * 0.008
		var water_noise := sin(TAU * 311.0 * t) * sin(TAU * 0.31 * t) * 0.004
		var sample := low + pipe + water_noise
		ambience_playback.push_frame(Vector2(sample, sample))
		audio_phase += 1.0

func _process(delta: float) -> void:
	time += delta
	update_ambience()

	if flicker_duration <= 0.0:
		flicker_timer -= delta
		if flicker_timer <= 0.0:
			flicker_duration = randf_range(0.12, 0.28)
			flicker_timer = randf_range(6.0, 10.0)
	if flicker_duration > 0.0:
		flicker_duration -= delta
		var pulse := 0.18 if int(time * 38.0) % 2 == 0 else 1.0
		for light in room_lights:
			light.light_energy = 1.15 * pulse
	else:
		for i in range(room_lights.size()):
			room_lights[i].light_energy = 1.08 + sin(time * 1.1 + i * 1.8) * 0.07

	for i in range(droplets.size()):
		var origin := droplet_origins[i]
		var drop := droplets[i]
		var y := origin.y - fmod(time * droplet_speeds[i], 2.0)
		if y < 0.12:
			y = origin.y
		drop.position = Vector3(origin.x, y, origin.z)

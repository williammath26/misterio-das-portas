extends Node3D

signal completed

const START := Vector3(0, 0.82, 2.2)
const WATER_LEVEL := 0.08
const PLATFORM_HEIGHT := 0.72
const ISLAND_HEIGHT := -1.1
const CREATURE_SPEED := 3.0
const CREATURE_MODEL := "res://modelos/afogado.glb"

var player: CharacterBody3D
var main_ref: Node
var return_door: Node3D
var creature: Node3D
var creature_model: Node3D
var creature_head: Node3D
var creature_arm_left: Node3D
var creature_arm_right: Node3D
var creature_time := 0.0
var creature_spawn := Vector3(0, -0.95, -61.0)
var pressure_plate_position := Vector3(0, 0.99, -1.5)
var room_lights: Array[OmniLight3D] = []
var wall_emergency_lights: Array[OmniLight3D] = []
var power_flicker_countdown := 3.0
var power_flicker_time := 0.0
var power_flicker_phase := 0.0
var valve_wheels: Array[Node3D] = []
var valve_lamps: Array[MeshInstance3D] = []
var valve_count := 0
var plate_activated := false
var creature_stunned := 0.0
var creature_active := false
var caught_cooldown := 0.0
var time := 0.0
var audio_phase := 0.0
var ambience_playback: AudioStreamGeneratorPlayback
var droplets: Array[MeshInstance3D] = []
var droplet_origins: Array[Vector3] = []
var droplet_speeds: Array[float] = []
var water_material: ShaderMaterial
var plate_light: OmniLight3D
var plate_mesh: MeshInstance3D
var creature_captured := false
var trap_frame: MeshInstance3D
var trap_floor_collision: CollisionShape3D
var trap_warning_lights: Array[OmniLight3D] = []

func build(main: Node) -> void:
	main_ref = main
	var metal := make_material(Color(0.075, 0.095, 0.105), 0.42, 0.72)
	var dark_metal := make_material(Color(0.025, 0.035, 0.04), 0.68, 0.55)
	var concrete := make_material(Color(0.105, 0.125, 0.14), 0.92, 0.0)
	var hazard_yellow := make_material(Color(0.78, 0.39, 0.055), 0.62, 0.25)
	
	# Câmara industrial ampliada: 40 m de largura por quase 70 m de comprimento.
	# O piso fica mais próximo da superfície para permitir sair da água e alcançar ilhas.
	main.box(self, Vector3(0, -2.0, -29.5), Vector3(40.0, 0.35, 69.0), concrete)
	main.box(self, Vector3(0, 5.0, -29.5), Vector3(40.0, 0.35, 69.0), concrete)
	main.box(self, Vector3(-20.0, 1.5, -29.5), Vector3(0.35, 7.0, 69.0), concrete)
	main.box(self, Vector3(20.0, 1.5, -29.5), Vector3(0.35, 7.0, 69.0), concrete)
	main.box(self, Vector3(0, 1.5, -64.0), Vector3(40.0, 7.0, 0.35), concrete)

	# Parede atrás da entrada: impede cair para fora do mapa.
	main.box(self, Vector3(0, 1.5, 5.4), Vector3(40.0, 7.0, 0.35), concrete)

	# Água cobre o piso inferior; o jogador pode cair nela e continuar explorando.
	var water := MeshInstance3D.new()
	var water_plane := PlaneMesh.new()
	water_plane.size = Vector2(39.2, 68.0)
	water.mesh = water_plane
	water.position = Vector3(0, WATER_LEVEL, -29.5)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
void fragment() {
	vec2 uv = UV;
	float a = sin(uv.x * 41.0 + TIME * 0.72) * 0.035;
	float b = sin(uv.y * 33.0 - TIME * 0.51) * 0.035;
	float c = sin((uv.x * 1.7 + uv.y) * 91.0 + TIME * 1.1) * 0.018;
	float glint = clamp(0.48 + a + b + c, 0.0, 1.0);
	ALBEDO = mix(vec3(0.006, 0.025, 0.032), vec3(0.10, 0.19, 0.21), glint);
	METALLIC = 0.42;
	ROUGHNESS = 0.13;
	ALPHA = 0.56;
	EMISSION = vec3(0.003, 0.012, 0.016);
}
"""
	water_material = ShaderMaterial.new()
	water_material.shader = shader
	water.material_override = water_material
	add_child(water)

	# Tanques industriais e tubulações nas laterais.
	for side in [-1.0, 1.0]:
		for z in [-10.0, -27.0, -44.0, -58.0]:
			make_cylinder(Vector3(side * 15.8, 0.35, z), 2.2, 5.8, concrete)
			make_pipe(Vector3(side * 18.1, 2.9, z - 2.0), Vector3(0.28, 0.28, 12.0), metal)
			make_pipe(Vector3(side * 13.0, 3.8, z + 1.0), Vector3(0.20, 0.20, 10.0), metal)
		make_pipe(Vector3(side * 18.7, 1.6, -29.5), Vector3(0.34, 0.34, 62.0), dark_metal)

	# Plataforma inicial com a armadilha perto do ponto de nascimento.
	# O vão fica coberto por uma placa com colisão até a captura.
	var trap_z := -1.5
	# Quatro bordas deixam uma abertura exatamente do tamanho da placa (2.65 x 2.65).
	main_ref.box(self, Vector3(-1.775, PLATFORM_HEIGHT, trap_z), Vector3(0.9, 0.42, 8.0), metal)
	main_ref.box(self, Vector3(1.775, PLATFORM_HEIGHT, trap_z), Vector3(0.9, 0.42, 8.0), metal)
	main_ref.box(self, Vector3(0, PLATFORM_HEIGHT, trap_z - 1.775), Vector3(4.45, 0.42, 0.9), metal)
	main_ref.box(self, Vector3(0, PLATFORM_HEIGHT, trap_z + 1.775), Vector3(4.45, 0.42, 0.9), metal)
	# Pisos de aproximação nos dois lados da armadilha mantêm o caminho contínuo.
	main_ref.box(self, Vector3(0, PLATFORM_HEIGHT, trap_z + 3.0), Vector3(6.4, 0.42, 2.9), metal)
	main_ref.box(self, Vector3(0, PLATFORM_HEIGHT, trap_z - 3.0), Vector3(6.4, 0.42, 2.9), metal)
	for side in [-1.0, 1.0]:
		main_ref.box(self, Vector3(side * 1.325, PLATFORM_HEIGHT + 0.24, trap_z), Vector3(0.10, 0.06, 2.85), hazard_yellow, false)
		main_ref.box(self, Vector3(0, PLATFORM_HEIGHT + 0.24, trap_z + side * 1.325), Vector3(2.85, 0.06, 0.10), hazard_yellow, false)
	# Ilhas metálicas mais baixas e bem afastadas umas das outras.
	# O jogador pode atravessar a água pelo fundo e saltar para essas plataformas.
	var island_positions := [Vector3(-5.0, ISLAND_HEIGHT, -13.0), Vector3(5.0, ISLAND_HEIGHT, -26.0), Vector3(-5.0, ISLAND_HEIGHT, -40.0), Vector3(5.0, ISLAND_HEIGHT, -54.0)]
	for island_pos in island_positions:
		build_platform(island_pos, Vector3(6.2, 0.42, 4.8), metal, hazard_yellow)

	# Passarela plana da plataforma até a porta de retorno.
	main.box(self, Vector3(0, PLATFORM_HEIGHT, 4.1), Vector3(6.4, 0.42, 2.3), metal)
	# Rampas dos dois lados: sobem do fundo alagado até a plataforma, sem pular.
	var ramp_angle := atan2(2.755, 4.8)
	for side in [-1.0, 1.0]:
		var ramp: StaticBody3D = main.box(self, Vector3(side * 5.55, -0.534, 1.5), Vector3(5.534, 0.2, 1.8), metal)
		(ramp.get_parent() as Node3D).rotation.z = -side * ramp_angle

	# Suportes altos, pilares e travessas destacam a escala da instalação.
	for pos in [Vector3(-5.0, -0.1, -13.0), Vector3(5.0, -0.1, -26.0), Vector3(-5.0, -0.1, -40.0), Vector3(5.0, -0.1, -54.0)]:
		main.box(self, pos, Vector3(0.42, 3.2, 0.42), dark_metal)
		main.box(self, pos + Vector3(0, -1.45, 0), Vector3(1.8, 0.18, 1.8), metal)

	# Estruturas superiores, cabos e luminárias industriais por toda a extensão.
	for z in [-4.0, -15.0, -27.0, -39.0, -51.0, -61.0]:
		main.box(self, Vector3(0, 4.25, z), Vector3(39.0, 0.22, 0.28), dark_metal, false)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 3.95, z)
		lamp.light_color = Color(0.48, 0.68, 0.76)
		lamp.light_energy = 1.6
		lamp.omni_range = 13.0
		add_child(lamp)
		room_lights.append(lamp)
		var fixture := make_material(Color(0.55, 0.72, 0.78), 0.35, 0.0)
		fixture.emission_enabled = true
		fixture.emission = Color(0.28, 0.52, 0.62)
		fixture.emission_energy_multiplier = 2.0
		main.box(self, Vector3(0, 4.12, z), Vector3(1.25, 0.09, 0.28), fixture, false)

	# Luzes vermelhas de emergência nas paredes.
	for side in [-1.0, 1.0]:
		for z in [-8.0, -23.0, -38.0, -53.0, -61.0]:
			var warning := OmniLight3D.new()
			warning.position = Vector3(side * 19.0, 2.1, z)
			warning.light_color = Color(0.9, 0.035, 0.018)
			warning.light_energy = 0.75
			warning.omni_range = 5.5
			add_child(warning)
			wall_emergency_lights.append(warning)

	# Válvulas posicionadas em ilhas distantes, incentivando explorar a câmara.
	create_valve(Vector3(-5.0, ISLAND_HEIGHT, -13.0), 1)
	create_valve(Vector3(5.0, ISLAND_HEIGHT, -26.0), 2)
	create_valve(Vector3(5.0, ISLAND_HEIGHT, -54.0), 3)

	# Armadilha vermelha perto do nascimento do jogador (START fica em z=2.2).
	# A placa é um piso físico: só perde a colisão quando a criatura é capturada.
	pressure_plate_position = Vector3(0, PLATFORM_HEIGHT + 0.27, trap_z)
	trap_frame = MeshInstance3D.new()
	var frame_box := BoxMesh.new()
	frame_box.size = Vector3(3.8, 0.18, 3.8)
	trap_frame.mesh = frame_box
	trap_frame.position = pressure_plate_position + Vector3(0, -0.12, 0)
	trap_frame.material_override = make_material(Color(0.035, 0.045, 0.05), 0.42, 0.78)
	add_child(trap_frame)

	plate_mesh = MeshInstance3D.new()
	var plate_box := BoxMesh.new()
	plate_box.size = Vector3(2.65, 0.08, 2.65)
	plate_mesh.mesh = plate_box
	plate_mesh.position = pressure_plate_position
	var plate_mat := make_material(Color(0.42, 0.012, 0.008), 0.28, 0.35)
	plate_mat.emission_enabled = true
	plate_mat.emission = Color(0.75, 0.012, 0.004)
	plate_mat.emission_energy_multiplier = 0.7
	plate_mesh.material_override = plate_mat
	add_child(plate_mesh)

	var trap_floor := StaticBody3D.new()
	trap_floor.position = pressure_plate_position
	trap_floor_collision = CollisionShape3D.new()
	var trap_floor_shape := BoxShape3D.new()
	trap_floor_shape.size = Vector3(2.65, 0.18, 2.65)
	trap_floor_collision.shape = trap_floor_shape
	trap_floor.add_child(trap_floor_collision)
	add_child(trap_floor)

	for side in [-1.0, 1.0]:
		for axis in [0, 1]:
			var strip := MeshInstance3D.new()
			var strip_box := BoxMesh.new()
			strip_box.size = Vector3(0.12, 0.035, 3.25) if axis == 0 else Vector3(3.25, 0.035, 0.12)
			strip.mesh = strip_box
			strip.position = pressure_plate_position + (Vector3(side * 1.72, 0.12, 0) if axis == 0 else Vector3(0, 0.12, side * 1.72))
			strip.material_override = plate_mat
			add_child(strip)

	plate_light = OmniLight3D.new()
	plate_light.position = pressure_plate_position + Vector3(0, 1.0, 0)
	plate_light.light_color = Color(1.0, 0.025, 0.008)
	plate_light.light_energy = 0.0
	plate_light.omni_range = 7.0
	add_child(plate_light)
	for side in [-1.0, 1.0]:
		var warning_light := OmniLight3D.new()
		warning_light.position = pressure_plate_position + Vector3(side * 2.25, 0.65, 0)
		warning_light.light_color = Color(1.0, 0.02, 0.005)
		warning_light.light_energy = 0.0
		warning_light.omni_range = 4.0
		add_child(warning_light)
		trap_warning_lights.append(warning_light)

	# Porta de retorno: permanece trancada até o enigma ser resolvido.
	return_door = main.build_door(Vector3(0, PLATFORM_HEIGHT + 0.21, 5.15), PI, false, self)
	return_door.set("title", "Saída para o corredor")
	return_door.set("locked", true)
	return_door.set("action", main.travel.bind(return_door, Vector3(0, 0.05, -6.0), -PI / 2.0))

	build_creature()
	build_droplets()
	build_ambience()
	if player and player.has_signal("interact_requested"):
		var interact_callback := Callable(self, "_on_player_interact")
		if not player.is_connected("interact_requested", interact_callback):
			player.connect("interact_requested", interact_callback)
	if player and player.has_signal("flare_requested"):
		var flare_callback := Callable(self, "_on_player_flare")
		if not player.is_connected("flare_requested", flare_callback):
			player.connect("flare_requested", flare_callback)
	if main_ref.get("water_status") is Label:
		(main_ref.get("water_status") as Label).text = "Válvulas: 0/3 | Na água, fuja do Observador; nas plataformas, mantenha distância"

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

func make_cylinder(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	mesh.mesh = cylinder
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)

func build_platform(pos: Vector3, size: Vector3, metal: Material, hazard: Material) -> void:
	main_ref.box(self, pos, size, metal)
	for side in [-1.0, 1.0]:
		var rail_pos := pos + Vector3(side * (size.x * 0.5 - 0.08), 0.62, 0)
		main_ref.box(self, rail_pos, Vector3(0.12, 0.82, size.z - 0.4), metal, false)
		main_ref.box(self, rail_pos + Vector3(0, -0.34, 0), Vector3(0.16, 0.12, size.z - 0.4), hazard, false)
	for z_offset in [-size.z * 0.5 + 0.25, size.z * 0.5 - 0.25]:
		main_ref.box(self, pos + Vector3(0, 0.25, z_offset), Vector3(size.x - 0.2, 0.12, 0.12), hazard, false)

func lamp_material(color: Color) -> StandardMaterial3D:
	var mat := make_material(color, 0.3, 0.0)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	return mat

# Animação de abertura: o volante gira, a lâmpada fica verde e sai um jato de água.
func open_valve(index: int) -> void:
	var wheel := valve_wheels[index]
	var tween := create_tween()
	tween.tween_property(wheel, "rotation:z", -TAU * 2.0, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func():
		valve_lamps[index].material_override = lamp_material(Color(0.05, 1.0, 0.25))
		spray_water(wheel.position + Vector3(0, -0.45, 0.1)))

func spray_water(pos: Vector3) -> void:
	var spray := CPUParticles3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.035
	drop.height = 0.07
	drop.material = make_material(Color(0.45, 0.7, 0.8), 0.1, 0.1)
	spray.mesh = drop
	spray.position = pos
	spray.amount = 90
	spray.lifetime = 0.8
	spray.direction = Vector3(0, 0.25, 1)
	spray.spread = 14.0
	spray.initial_velocity_min = 2.0
	spray.initial_velocity_max = 3.5
	spray.gravity = Vector3(0, -6.0, 0)
	add_child(spray)
	var stop := create_tween()
	stop.tween_interval(3.0)
	stop.tween_callback(func(): spray.emitting = false)
	stop.tween_interval(1.0)
	stop.tween_callback(spray.queue_free)

func create_valve(pos: Vector3, index: int) -> void:
	var frame_mat := make_material(Color(0.16, 0.18, 0.18), 0.55, 0.72)
	var wheel_mat := make_material(Color(0.62, 0.19, 0.055), 0.42, 0.62)
	main_ref.box(self, pos + Vector3(0, 0.35, 0), Vector3(0.85, 0.7, 0.55), frame_mat)
	var axle := MeshInstance3D.new()
	var axle_mesh := CylinderMesh.new()
	axle_mesh.top_radius = 0.09
	axle_mesh.bottom_radius = 0.09
	axle_mesh.height = 0.5
	axle.mesh = axle_mesh
	axle.position = pos + Vector3(0, 0.95, 0.32)
	axle.rotation.x = PI / 2.0
	axle.material_override = frame_mat
	add_child(axle)
	# Volante: um nó único, para girar inteiro.
	var wheel := Node3D.new()
	wheel.position = pos + Vector3(0, 1.12, 0.58)
	add_child(wheel)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.25
	torus.outer_radius = 0.34
	ring.mesh = torus
	ring.rotation.x = PI / 2.0
	ring.material_override = wheel_mat
	wheel.add_child(ring)
	for spoke in range(4):
		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(0.52, 0.055, 0.055)
		bar.mesh = bar_mesh
		bar.rotation.z = float(spoke) * PI / 4.0
		bar.material_override = wheel_mat
		wheel.add_child(bar)
	# Lâmpada: vermelha fechada, verde aberta.
	var lamp := MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.09
	bulb.height = 0.18
	lamp.mesh = bulb
	lamp.position = pos + Vector3(0, 1.7, 0.3)
	lamp.material_override = lamp_material(Color(1.0, 0.04, 0.02))
	add_child(lamp)
	valve_lamps.append(lamp)
	# Colisor dedicado para a interação por raycast.
	var target := StaticBody3D.new()
	target.position = wheel.position
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.62
	collision.shape = sphere
	target.add_child(collision)
	target.set_meta("water_action", "valve_%d" % index)
	add_child(target)
	valve_wheels.append(wheel)

func build_creature() -> void:
	creature = Node3D.new()
	creature.position = creature_spawn
	add_child(creature)
	if ResourceLoader.exists(CREATURE_MODEL):
		build_creature_model()
		return
	# Sem o modelo, usa o monstro de formas simples.
	var skin := make_material(Color(0.018, 0.027, 0.03), 0.24, 0.22)
	var wet_skin := make_material(Color(0.055, 0.075, 0.078), 0.18, 0.32)
	var eye_mat := make_material(Color(0.22, 0.72, 0.68), 0.18, 0.05)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(0.12, 0.65, 0.58)
	eye_mat.emission_energy_multiplier = 1.4
	add_creature_capsule(Vector3(0, 0.62, 0), 0.42, 1.35, skin)
	add_creature_sphere(Vector3(0, 1.48, -0.04), Vector3(0.28, 0.42, 0.25), wet_skin)
	add_creature_capsule(Vector3(-0.43, 0.55, 0), 0.105, 1.5, skin, Vector3(0, 0, -0.13))
	add_creature_capsule(Vector3(0.43, 0.55, 0), 0.105, 1.5, skin, Vector3(0, 0, 0.13))
	add_creature_capsule(Vector3(-0.17, -0.12, 0), 0.13, 0.95, skin, Vector3(0, 0, -0.08))
	add_creature_capsule(Vector3(0.17, -0.12, 0), 0.13, 0.95, skin, Vector3(0, 0, 0.08))
	add_creature_sphere(Vector3(-0.105, 1.52, -0.255), Vector3(0.045, 0.055, 0.035), eye_mat)
	add_creature_sphere(Vector3(0.105, 1.52, -0.255), Vector3(0.045, 0.055, 0.035), eye_mat)
	# Anéis de ondulação acompanham a criatura sob a superfície.
	for radius in [0.55, 0.9, 1.25]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius
		torus.outer_radius = radius + 0.035
		ring.mesh = torus
		ring.rotation.x = PI / 2.0
		ring.position.y = 0.42
		ring.material_override = make_material(Color(0.12, 0.25, 0.27), 0.2, 0.25)
		creature.add_child(ring)

func build_creature_model() -> void:
	creature_model = (load(CREATURE_MODEL) as PackedScene).instantiate() as Node3D
	creature_model.scale = Vector3.ONE * 0.9
	creature_model.position.y = 0.42
	creature.add_child(creature_model)
	creature_head = creature_model.find_child("Head", true, false) as Node3D
	creature_arm_left = creature_model.find_child("ArmL", true, false) as Node3D
	creature_arm_right = creature_model.find_child("ArmR", true, false) as Node3D

	# brilho fraco para a silhueta aparecer no escuro
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 1.9, -0.7)
	glow.light_color = Color(0.35, 0.8, 0.7)
	glow.light_energy = 0.3
	glow.omni_range = 2.0
	creature.add_child(glow)

# Braços e cabeça animados por código. Com o sinalizador, ela congela.
func update_creature_animation(delta: float) -> void:
	if creature_model == null or (creature_stunned > 0.0 and not creature_captured):
		return
	var chasing := creature_active or creature_captured
	creature_time += delta * (5.0 if chasing else 1.2)
	var wave := sin(creature_time)
	# perseguindo, ergue os braços e tenta agarrar; parada, só balança
	var reach := 0.75 if chasing else 0.0
	var swing := 0.35 if chasing else 0.06
	var blend := minf(delta * 6.0, 1.0)
	if creature_arm_left:
		creature_arm_left.rotation.x = lerpf(creature_arm_left.rotation.x, reach + wave * swing, blend)
	if creature_arm_right:
		creature_arm_right.rotation.x = lerpf(creature_arm_right.rotation.x, reach * 0.6 - wave * swing, blend)
	if creature_head:
		creature_head.rotation.z = sin(creature_time * 0.37) * 0.18
		# tremor repentino da cabeça
		if sin(creature_time * 0.9) > 0.96:
			creature_head.rotation.z += randf_range(-0.12, 0.12)
	creature_model.position.y = 0.42 + sin(creature_time * 0.5) * 0.04

func add_creature_capsule(pos: Vector3, radius: float, height: float, mat: Material, tilt := Vector3.ZERO) -> void:
	var part := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	part.mesh = mesh
	part.position = pos
	part.rotation = tilt
	part.material_override = mat
	creature.add_child(part)

func add_creature_sphere(pos: Vector3, scale: Vector3, mat: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	part.mesh = mesh
	part.position = pos
	part.scale = scale * 2.0
	part.material_override = mat
	creature.add_child(part)

func build_droplets() -> void:
	for origin in [Vector3(-8.0, 3.4, -6.0), Vector3(9.0, 3.2, -18.0), Vector3(-7.0, 3.3, -30.0), Vector3(5.0, 3.5, -38.0), Vector3(-11.0, 3.4, -49.0), Vector3(12.0, 3.2, -59.0)]:
		var drop := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.035
		sphere.height = 0.09
		drop.mesh = sphere
		drop.material_override = make_material(Color(0.22, 0.48, 0.58), 0.08, 0.15)
		add_child(drop)
		droplets.append(drop)
		droplet_origins.append(origin)
		droplet_speeds.append(randf_range(0.7, 1.15))
		drop.position = origin

func build_ambience() -> void:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.5
	var audio := AudioStreamPlayer.new()
	audio.stream = stream
	audio.volume_db = -18.0
	add_child(audio)
	audio.play()
	ambience_playback = audio.get_stream_playback() as AudioStreamGeneratorPlayback

func _on_player_interact() -> void:
	if player == null:
		return
	var camera_node := player.get("camera") as Camera3D
	if camera_node == null:
		return
	var origin := camera_node.global_position
	var finish := origin + (-camera_node.global_transform.basis.z * 4.5)
	var query := PhysicsRayQueryParameters3D.create(origin, finish)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var target_object: Object = hit.get("collider")
	if not (target_object is Node):
		return
	var target_node := target_object as Node
	if not target_node.has_meta("water_action"):
		return
	var action_name := String(target_node.get_meta("water_action"))
	if action_name.begins_with("valve_"):
		var index := int(action_name.trim_prefix("valve_")) - 1
		if index >= 0 and index < valve_wheels.size() and not valve_wheels[index].get_meta("activated", false):
			valve_wheels[index].set_meta("activated", true)
			open_valve(index)
			valve_count += 1
			main_ref.show_message("Válvula %d/3 ativada" % valve_count)
			if main_ref.get("water_status") is Label:
				(main_ref.get("water_status") as Label).text = "Válvulas: %d/3" % valve_count
			if valve_count == 3:
				main_ref.show_message("As três válvulas estão abertas. Atraia a criatura até a placa submersa!")
				plate_light.light_energy = 1.8

func _process(delta: float) -> void:
	time += delta
	if player == null:
		return
	var local_player := to_local(player.global_position)
	var player_inside := absf(local_player.x) < 19.5 and local_player.z > -65.0 and local_player.z < 7.0
	if not player_inside:
		return
	if local_player.y < -6.0:
		reset_player("Você saiu do mapa e voltou à entrada.")
		return
	cull_lights(local_player.z)
	update_ambience()
	update_lights(delta)
	update_droplets(delta)
	update_creature(delta)
	update_creature_animation(delta)
	update_interaction_prompt()
	if caught_cooldown > 0.0:
		caught_cooldown -= delta
	# Cair na água não reinicia o jogador: o fundo da câmara é explorável.
	# O Observador passa a persegui-lo enquanto estiver submerso.

func update_creature(delta: float) -> void:
	if creature == null or player == null or creature_captured:
		return
	var camera_node := player.get("camera") as Camera3D
	if camera_node == null:
		return
	var local_player := to_local(player.global_position)
	var player_on_platform := player.is_on_floor() and local_player.y > -1.2
	var player_in_water := not player_on_platform
	var to_player := player.global_position - creature.global_position
	var horizontal := Vector3(to_player.x, 0.0, to_player.z)
	var camera_forward := -camera_node.global_transform.basis.z
	var camera_to_creature := creature.global_position - camera_node.global_position
	var looking_at_creature := camera_to_creature.length() > 0.1 and camera_forward.normalized().dot(camera_to_creature.normalized()) > 0.72
	if creature_stunned <= 0.0:
		if player_in_water or looking_at_creature:
			# Na água ela sempre persegue; nas ilhas, avança quando percebe que está sendo observada.
			creature_active = true
			if player_in_water:
				var water_target_y := player.global_position.y + 0.35
				creature.global_position.y = lerpf(creature.global_position.y, water_target_y, minf(delta * 1.8, 1.0))
			else:
				creature.global_position.y = lerpf(creature.global_position.y, WATER_LEVEL - 0.5, minf(delta * 1.2, 1.0))
			if horizontal.length() > 0.1:
				creature.global_position += horizontal.normalized() * CREATURE_SPEED * delta
				creature.look_at(Vector3(player.global_position.x, creature.global_position.y, player.global_position.z), Vector3.UP)
		else:
			# Se o jogador desvia o olhar enquanto está numa ilha, o Observador recua.
			creature_active = false
			var away := Vector3(creature.global_position.x - player.global_position.x, 0.0, creature.global_position.z - player.global_position.z)
			if away.length() > 0.1 and away.length() < 9.0:
				creature.global_position += away.normalized() * (CREATURE_SPEED * 0.85) * delta
			creature.global_position.y = lerpf(creature.global_position.y, WATER_LEVEL - 0.5, minf(delta * 1.2, 1.0))
	if creature_stunned > 0.0:
		creature_stunned -= delta
	# A armadilha tem prioridade sobre o contato: se a criatura alcançou o poço,
	# ela é capturada antes de poder alcançar o jogador.
	if valve_count == 3 and not plate_activated and not creature_captured:
		# pressure_plate_position está em coordenadas locais da sala; a criatura está em globais.
		# Converter antes de medir evita o deslocamento de 60 m da WaterRoom no mundo.
		var creature_local := to_local(creature.global_position)
		var plate_distance := Vector2(creature_local.x - pressure_plate_position.x, creature_local.z - pressure_plate_position.z).length()
		if plate_distance < 2.6:
			trigger_creature_trap()
			return

	var horizontal_distance := Vector2(creature.global_position.x - player.global_position.x, creature.global_position.z - player.global_position.z).length()
	if horizontal_distance < 1.35 and caught_cooldown <= 0.0 and player_in_water and creature_stunned <= 0.0:
		reset_player("ELA TE ALCANÇOU NA ÁGUA! Suba em uma plataforma para escapar.")

func trigger_creature_trap() -> void:
	plate_activated = true
	creature_captured = true
	creature_stunned = 99.0
	creature_active = false
	plate_light.light_energy = 5.5
	for warning_light in trap_warning_lights:
		warning_light.light_energy = 2.8
	var activated_mat := make_material(Color(0.95, 0.025, 0.008), 0.22, 0.45)
	activated_mat.emission_enabled = true
	activated_mat.emission = Color(1.0, 0.012, 0.002)
	activated_mat.emission_energy_multiplier = 3.5
	plate_mesh.material_override = activated_mat
	main_ref.show_message("A ARMADILHA DISPAROU! A CRIATURA ESTÁ CAINDO!")
	if main_ref.get("water_status") is Label:
		(main_ref.get("water_status") as Label).text = "Armadilha ativada! Fuja para a saída!"

	# Centraliza a criatura sobre o vão e alinha sua altura à placa antes da queda.
	# Desativa a colisão primeiro, para o piso realmente desaparecer sob a criatura.
	trap_floor_collision.set_deferred("disabled", true)
	var trap_center := Vector3(pressure_plate_position.x, 1.05, pressure_plate_position.z)
	var align_tween := create_tween()
	align_tween.tween_property(creature, "global_position", to_global(trap_center), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	align_tween.tween_callback(func():
		# Animações separadas evitam que uma etapa sequencial bloqueie a queda.
		var plate_tween := create_tween()
		plate_tween.tween_property(plate_mesh, "position:y", pressure_plate_position.y - 3.2, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		var creature_tween := create_tween()
		creature_tween.tween_property(creature, "global_position", to_global(trap_center + Vector3(0, -4.2, 0)), 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		creature_tween.parallel().tween_property(creature, "scale", Vector3(0.55, 0.55, 0.55), 0.55)
		creature_tween.tween_property(creature, "scale", Vector3(0.04, 0.04, 0.04), 0.45)
		creature_tween.tween_callback(func():
			creature.visible = false
			plate_mesh.visible = false
		)
	)
	var unlock := create_tween()
	unlock.tween_interval(1.65)
	unlock.tween_callback(func():
		return_door.set("locked", false)
		return_door.set("title", "SAÍDA LIBERADA")
		main_ref.show_message("A criatura foi engolida pelo poço! A saída está aberta. FUJA!")
		emit_signal("completed")
	)

func reset_player(message_text: String) -> void:
	caught_cooldown = 2.5
	player.set_meta("flare_charges", 2) # sinalizadores voltam ao reiniciar
	player.velocity = Vector3.ZERO
	player.global_position = global_position + START
	creature.global_position = to_global(creature_spawn)
	main_ref.show_message(message_text)

# O renderizador Mobile aceita poucas luzes por objeto: só as próximas ficam ligadas.
func cull_lights(player_z: float) -> void:
	for light in room_lights:
		light.visible = absf(light.position.z - player_z) < 13.0
	for light in wall_emergency_lights:
		light.visible = absf(light.position.z - player_z) < 9.0
	plate_light.visible = absf(plate_light.position.z - player_z) < 12.0
	for light in trap_warning_lights:
		light.visible = plate_light.visible

func update_lights(delta: float) -> void:
	if player != null and bool(player.get("battery_depleted")):
		if power_flicker_time <= 0.0:
			power_flicker_countdown -= delta
			if power_flicker_countdown <= 0.0:
				power_flicker_time = randf_range(0.24, 0.5)
				power_flicker_countdown = randf_range(3.5, 6.0)
				power_flicker_phase = 0.0
		else:
			power_flicker_time -= delta
			power_flicker_phase += delta
		var pulse_energy := 1.8 if power_flicker_time > 0.0 and int(power_flicker_phase * 30.0) % 2 == 0 else 0.008
		for light in room_lights:
			light.light_energy = pulse_energy
		for warning in wall_emergency_lights:
			warning.light_energy = pulse_energy * 0.55
		return
	for warning in wall_emergency_lights:
		warning.light_energy = 0.75
	for i in range(room_lights.size()):
		var pulse := 0.18 if int(time * 34.0 + i * 5.0) % 29 == 0 else 1.0
		room_lights[i].light_energy = (1.35 + sin(time * 1.15 + i * 1.7) * 0.16) * pulse

func update_droplets(delta: float) -> void:
	for i in range(droplets.size()):
		var origin := droplet_origins[i]
		var y := origin.y - fmod(time * droplet_speeds[i], 3.3)
		if y < WATER_LEVEL:
			y = origin.y
		droplets[i].position = Vector3(origin.x, y, origin.z)

func update_ambience() -> void:
	if ambience_playback == null:
		return
	var frames := ambience_playback.get_frames_available()
	for i in range(frames):
		var t := audio_phase / 22050.0
		var hum := sin(TAU * 39.0 * t) * 0.014
		var pipe := sin(TAU * 67.0 * t + sin(t * 0.4)) * 0.007
		var pulse := sin(TAU * 0.23 * t) * 0.003
		var sample := hum + pipe + pulse
		ambience_playback.push_frame(Vector2(sample, sample))
		audio_phase += 1.0

func update_interaction_prompt() -> void:
	if player == null or not (main_ref.get("prompt") is Label):
		return
	var camera_node := player.get("camera") as Camera3D
	if camera_node == null:
		return
	var origin := camera_node.global_position
	var finish := origin + (-camera_node.global_transform.basis.z * 4.5)
	var query := PhysicsRayQueryParameters3D.create(origin, finish)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var prompt_label := main_ref.get("prompt") as Label
	if main_ref.get("water_status") is Label and not plate_activated:
		(main_ref.get("water_status") as Label).text = "Válvulas: %d/3" % valve_count
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		if collider is Node and (collider as Node).has_meta("water_action"):
			prompt_label.text = "[E] Girar válvula"
			return
	if valve_count < 3:
		prompt_label.text = "Encontre as 3 válvulas  ·  Na água ela persegue você; suba nas plataformas  ·  G: sinalizador"
	elif not plate_activated:
		prompt_label.text = "Atraia a criatura até a ARMADILHA VERMELHA"
	else:
		prompt_label.text = "CORRA! Volte à porta de saída"

func _on_player_flare() -> void:
	if player == null or creature == null:
		return
	var local_player := to_local(player.global_position)
	if absf(local_player.x) >= 19.5 or local_player.z <= -65.0 or local_player.z >= 7.0:
		return
	var charges := int(player.get_meta("flare_charges", 2))
	if charges <= 0:
		main_ref.show_message("Você não tem mais sinalizadores!")
		return
	charges -= 1
	player.set_meta("flare_charges", charges)
	creature_stunned = maxf(creature_stunned, 4.0)
	var camera_node := player.get("camera") as Camera3D
	if camera_node == null:
		return
	var flare_position := player.global_position + Vector3(0, 1.15, 0) - camera_node.global_transform.basis.z * 1.25
	var flare := MeshInstance3D.new()
	var flare_mesh := SphereMesh.new()
	flare_mesh.radius = 0.12
	flare_mesh.height = 0.24
	flare.mesh = flare_mesh
	var flare_material := make_material(Color(1.0, 0.055, 0.012), 0.25, 0.0)
	flare_material.emission_enabled = true
	flare_material.emission = Color(1.0, 0.035, 0.008)
	flare_material.emission_energy_multiplier = 5.0
	flare.material_override = flare_material
	add_child(flare)
	flare.global_position = flare_position
	var flare_light := OmniLight3D.new()
	flare_light.light_color = Color(1.0, 0.055, 0.018)
	flare_light.light_energy = 5.0
	flare_light.omni_range = 8.0
	add_child(flare_light)
	flare_light.global_position = flare_position
	var tween := create_tween()
	tween.tween_property(flare_light, "light_energy", 0.0, 3.0)
	tween.tween_callback(flare_light.queue_free)
	var flare_tween := create_tween()
	flare_tween.tween_interval(3.0)
	flare_tween.tween_callback(flare.queue_free)
	main_ref.show_message("SINALIZADOR! A criatura ficará imóvel por 4 segundos. Restam: %d" % charges)

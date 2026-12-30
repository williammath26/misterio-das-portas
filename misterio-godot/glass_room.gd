extends Node3D

signal fell
signal completed

# Ponte ampliada: percurso longo, duas placas por fileira e vãos laterais.
const ROWS := 12
const LENGTH := 1.85
const BRIDGE_START_Z := -0.25
const START := Vector3(0, 0.05, 2.2)
const END_PLATFORM_Z := -24.75

var player: CharacterBody3D
var tiles: Array = []
var safe: Array = []
var falling := false
var done := false
var room_lights: Array[OmniLight3D] = []
var flicker_countdown := 4.0
var flicker_time := 0.0
var flicker_phase := 0.0

func build(main: Node) -> void:
	var stone: Material = main.material("teto", 0.5)
	var metal: Material = main.flat(Color(0.055, 0.075, 0.09))
	var trim: Material = main.flat(Color(0.16, 0.22, 0.25))
	var start_floor_z := 2.0

	# Plataformas largas de entrada e saída, com acabamento metálico.
	main.box(self, Vector3(0, -0.1, start_floor_z), Vector3(5.0, 0.24, 4.5), stone)
	main.box(self, Vector3(0, -0.1, END_PLATFORM_Z), Vector3(5.0, 0.24, 4.5), stone)
	for x in [-2.42, 2.42]:
		main.box(self, Vector3(x, 0.04, start_floor_z), Vector3(0.12, 0.08, 4.35), trim, false)
		main.box(self, Vector3(x, 0.04, END_PLATFORM_Z), Vector3(0.12, 0.08, 4.35), trim, false)

	# Treliças laterais e travessas dão escala e profundidade à estrutura.
	for side in [-1.0, 1.0]:
		main.box(self, Vector3(side * 2.55, -0.55, -11.2), Vector3(0.18, 1.1, 25.0), metal, false)
		for row in range(0, ROWS + 1, 2):
			var z := BRIDGE_START_Z - LENGTH * row
			main.box(self, Vector3(side * 2.55, -0.55, z), Vector3(0.22, 1.1, 0.22), trim, false)
			main.box(self, Vector3(side * 1.75, -1.05, z), Vector3(1.65, 0.12, 0.12), metal, false)
		for z in [-5.0, -11.0, -17.0, -23.0]:
			main.box(self, Vector3(side * 2.55, 1.8, z), Vector3(0.12, 0.12, 0.12), trim, false)

	# Placas transparentes mais largas e compridas, com separação entre os lados.
	for row in ROWS:
		var pair: Array = []
		for side in 2:
			var x := -0.82 if side == 0 else 0.82
			var z := BRIDGE_START_Z - LENGTH * (row + 0.5)
			pair.append(make_tile(Vector3(x, -0.06, z)))
		tiles.append(pair)

	# Luminárias distribuídas por toda a extensão da ponte.
	for z in [2.0, -3.5, -9.0, -14.5, -20.0, -25.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.4, z)
		light.light_color = Color(0.45, 0.8, 0.9)
		light.light_energy = 0.9
		light.omni_range = 9.0
		light.shadow_enabled = true
		add_child(light)
		room_lights.append(light)

	# Vigas suspensas reforçam a sensação de uma ponte industrial enorme.
	for z in [-2.8, -8.4, -14.0, -19.6, -25.2]:
		main.box(self, Vector3(0, 4.2, z), Vector3(5.0, 0.16, 0.22), metal, false)
		for side in [-1.0, 1.0]:
			main.box(self, Vector3(side * 2.25, 3.55, z), Vector3(0.12, 1.35, 0.12), trim, false)

	shuffle()

func make_tile(pos: Vector3) -> Node3D:
	var tile := StaticBody3D.new()
	tile.position = pos
	add_child(tile)
	var size := Vector3(1.48, 0.14, LENGTH - 0.12)

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	tile.add_child(shape)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.85, 0.95, 0.24)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.045
	glass.metallic = 0.12
	glass.emission_enabled = true
	glass.emission = Color(0.04, 0.12, 0.15)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = glass
	tile.add_child(mesh)

	# Rachaduras mais legíveis nas placas perigosas.
	var cracks := Node3D.new()
	cracks.name = "Cracks"
	cracks.position.y = 0.075
	tile.add_child(cracks)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.85, 0.95, 1.0, 0.58)
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.emission_enabled = true
	white.emission = Color(0.22, 0.34, 0.38)
	for i in 7:
		var line := MeshInstance3D.new()
		var line_mesh := BoxMesh.new()
		line_mesh.size = Vector3(0.34 + 0.08 * (i % 3), 0.006, 0.014)
		line.mesh = line_mesh
		line.material_override = white
		var angle := i * 0.91
		line.position = Vector3(cos(angle), 0, -sin(angle)) * (0.18 + 0.05 * (i % 2))
		line.rotation.y = angle
		cracks.add_child(line)
	return tile

# Sorteia o lado seguro de cada fileira e restaura as placas.
func shuffle() -> void:
	safe.clear()
	for row in ROWS:
		safe.append(randi() % 2)
		for side in 2:
			var tile: StaticBody3D = tiles[row][side]
			tile.visible = true
			tile.collision_layer = 1
			tile.get_node("Cracks").visible = side != safe[row]

func restart() -> void:
	falling = false
	shuffle()
	player.collision_mask = 1
	player.velocity = Vector3.ZERO
	player.global_position = to_global(START)

func _physics_process(_delta: float) -> void:
	if not player:
		return
	var p := to_local(player.global_position)
	if absf(p.x) > 22.0:
		return
	if p.y < -7.0:
		restart()
		fell.emit()
		return
	if falling:
		return

	var bridge_end := BRIDGE_START_Z - ROWS * LENGTH
	if p.y < 0.25 and p.z < BRIDGE_START_Z and p.z > bridge_end and absf(p.x) < 1.85:
		var row := clampi(int((BRIDGE_START_Z - p.z) / LENGTH), 0, ROWS - 1)
		var side := 0 if p.x < 0.0 else 1
		if side != safe[row]:
			trigger_flicker(0.7)
			var tile: StaticBody3D = tiles[row][side]
			tile.visible = false
			tile.collision_layer = 0
			player.collision_mask = 0
			falling = true
	elif not done and p.z < END_PLATFORM_Z - 1.3 and p.y > -0.5 and absf(p.x) < 2.4:
		done = true
		completed.emit()

func trigger_flicker(duration: float) -> void:
	flicker_time = maxf(flicker_time, duration)
	flicker_phase = 0.0

func _process(delta: float) -> void:
	if not player or room_lights.is_empty():
		return
	var p := to_local(player.global_position)
	var player_in_room := absf(p.x) < 6.0 and p.z < 5.0 and p.z > -29.0
	if not player_in_room:
		for light in room_lights:
			light.light_energy = 0.9
		return

	if bool(player.get("battery_depleted")):
		if flicker_time <= 0.0:
			flicker_countdown -= delta
			if flicker_countdown <= 0.0:
				trigger_flicker(randf_range(0.28, 0.55))
				flicker_countdown = randf_range(3.5, 6.0)
		if flicker_time > 0.0:
			flicker_time -= delta
			flicker_phase += delta
			var emergency_pulse := 1.25 if int(flicker_phase * 30.0) % 2 == 0 else 0.035
			for light in room_lights:
				light.light_energy = emergency_pulse
		else:
			for light in room_lights:
				light.light_energy = 0.008
		return

	if flicker_time <= 0.0:
		flicker_countdown -= delta
		if flicker_countdown <= 0.0:
			trigger_flicker(randf_range(0.18, 0.38))
			flicker_countdown = randf_range(5.0, 8.0)

	if flicker_time > 0.0:
		flicker_time -= delta
		flicker_phase += delta
		var pulse := 0.12 if int(flicker_phase * 32.0) % 2 == 0 else 0.72
		for light in room_lights:
			light.light_energy = 0.9 * pulse
	else:
		for light in room_lights:
			light.light_energy = 0.9

extends Node3D

signal fell
signal completed
signal sliced

# Ponte ampliada: percurso longo, duas placas por fileira e vãos laterais.
const ROWS := 12
const LENGTH := 1.85
const BRIDGE_START_Z := -0.25
const START := Vector3(0, 0.05, 2.2)
const END_PLATFORM_Z := -24.75
# Segunda parte: depois da plataforma de canto, a ponte vira para +X.
const ROWS2 := 8
const BRIDGE2_START_X := 2.5
const FINAL_X := 19.55
const CHECKPOINT := Vector3(0, 0.05, END_PLATFORM_Z)
const PIVOT_HEIGHT := 4.2
const ARM := 3.3

var player: CharacterBody3D
var tiles: Array = []
var safe: Array = []
var tiles2: Array = []
var safe2: Array = []
var scythes: Array[Node3D] = []
var scythe_time := 0.0
var past_checkpoint := false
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
	main.box(self, Vector3(-2.42, 0.04, END_PLATFORM_Z), Vector3(0.12, 0.08, 4.35), trim, false)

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
		add_child(light)
		room_lights.append(light)

	# Vigas suspensas reforçam a sensação de uma ponte industrial enorme.
	for z in [-2.8, -8.4, -14.0, -19.6, -25.2]:
		main.box(self, Vector3(0, 4.2, z), Vector3(5.0, 0.16, 0.22), metal, false)
		for side in [-1.0, 1.0]:
			main.box(self, Vector3(side * 2.25, 3.55, z), Vector3(0.12, 1.35, 0.12), trim, false)

	build_second_part(main, stone, metal, trim)
	shuffle()

func build_second_part(main: Node, stone: Material, metal: Material, trim: Material) -> void:
	main.box(self, Vector3(FINAL_X, -0.1, END_PLATFORM_Z), Vector3(4.5, 0.24, 5.0), stone)

	for row in ROWS2:
		var pair: Array = []
		for side in 2:
			var x := BRIDGE2_START_X + LENGTH * (row + 0.5)
			var z := END_PLATFORM_Z + (-0.82 if side == 0 else 0.82)
			var tile := make_tile(Vector3(x, -0.06, z))
			tile.rotation.y = PI / 2.0
			pair.append(tile)
		tiles2.append(pair)

	for x in [6.0, 12.0, 18.5]:
		var light := OmniLight3D.new()
		light.position = Vector3(x, 3.4, END_PLATFORM_Z)
		light.light_color = Color(0.45, 0.8, 0.9)
		light.light_energy = 0.9
		light.omni_range = 9.0
		add_child(light)
		room_lights.append(light)

	# Duas foices entre as fileiras, balançando de um lado ao outro da ponte.
	for row in [2, 5]:
		var x: float = BRIDGE2_START_X + LENGTH * row
		main.box(self, Vector3(x, PIVOT_HEIGHT + 0.15, END_PLATFORM_Z), Vector3(0.25, 0.2, 7.6), metal, false)
		for side in [-1.0, 1.0]:
			main.box(self, Vector3(x, 2.1, END_PLATFORM_Z + side * 3.7), Vector3(0.18, 4.5, 0.18), trim, false)
		scythes.append(make_scythe(Vector3(x, PIVOT_HEIGHT, END_PLATFORM_Z)))

func make_scythe(pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	add_child(pivot)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.57, 0.6)
	steel.metallic = 0.85
	steel.roughness = 0.28
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	steel.emission_enabled = true
	steel.emission = Color(0.09, 0.015, 0.01)

	var rod := MeshInstance3D.new()
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.06
	rod_mesh.bottom_radius = 0.06
	rod_mesh.height = ARM
	rod.mesh = rod_mesh
	rod.material_override = steel
	rod.position.y = -ARM / 2.0
	pivot.add_child(rod)

	# Lâmina em meia-lua, no plano do balanço.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a := -1.0 + i / 8.0
		var b := a + 0.125
		var top_a := Vector3(0, 0.25 - 0.1 * a * a, a * 0.95)
		var top_b := Vector3(0, 0.25 - 0.1 * b * b, b * 0.95)
		var low_a := Vector3(0, -0.45 + 0.6 * a * a, a * 0.95)
		var low_b := Vector3(0, -0.45 + 0.6 * b * b, b * 0.95)
		for vertex in [top_a, top_b, low_a, top_b, low_b, low_a]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	var blade := MeshInstance3D.new()
	blade.mesh = surface.commit()
	blade.material_override = steel
	blade.position.y = -ARM
	pivot.add_child(blade)
	return pivot

func swing_scythes(delta: float) -> void:
	scythe_time += delta
	for i in scythes.size():
		scythes[i].rotation.x = sin(scythe_time * 1.8 + i * 2.1) * 1.0

func hit_by_scythe(p: Vector3) -> bool:
	for scythe in scythes:
		var angle := scythe.rotation.x
		var blade_y := PIVOT_HEIGHT - cos(angle) * ARM
		var blade_z := END_PLATFORM_Z - sin(angle) * ARM
		if absf(p.x - scythe.position.x) < 0.35 and absf(p.z - blade_z) < 0.95 and p.y < blade_y + 0.2 and p.y + 1.7 > blade_y - 0.4:
			return true
	return false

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
	return tile

# Sorteia o caminho uma vez; ele continua o mesmo depois de cair.
func shuffle() -> void:
	safe.clear()
	for row in ROWS:
		safe.append(randi() % 2)
	safe2.clear()
	for row in ROWS2:
		safe2.append(randi() % 2)

func reset_tiles() -> void:
	for pair in tiles + tiles2:
		for tile in pair:
			tile.visible = true
			tile.collision_layer = 1

# Depois da curva, volta para a plataforma de canto em vez do começo.
func restart() -> void:
	falling = false
	reset_tiles()
	player.collision_mask = 1
	player.velocity = Vector3.ZERO
	player.global_position = to_global(CHECKPOINT if past_checkpoint else START)
	player.rotation.y = -PI / 2.0 if past_checkpoint else 0.0

func break_tile(tile: StaticBody3D) -> void:
	trigger_flicker(0.7)
	tile.visible = false
	tile.collision_layer = 0
	player.collision_mask = 0
	falling = true

func _physics_process(delta: float) -> void:
	swing_scythes(delta)
	if not player:
		return
	var p := to_local(player.global_position)
	if absf(p.x) > 30.0:
		return
	if p.y < -7.0:
		restart()
		fell.emit()
		return
	if falling:
		return
	if hit_by_scythe(p):
		restart()
		sliced.emit()
		return

	if player.is_on_floor():
		if p.z > -22.0:
			past_checkpoint = false
		elif p.z > -27.5:
			past_checkpoint = true

	if p.y >= 0.25:
		pass # no ar
	elif p.z < BRIDGE_START_Z and p.z > BRIDGE_START_Z - ROWS * LENGTH and absf(p.x) < 1.85:
		var row := clampi(int((BRIDGE_START_Z - p.z) / LENGTH), 0, ROWS - 1)
		var side := 0 if p.x < 0.0 else 1
		if side != safe[row]:
			break_tile(tiles[row][side])
	elif p.x > BRIDGE2_START_X and p.x < BRIDGE2_START_X + ROWS2 * LENGTH and absf(p.z - END_PLATFORM_Z) < 1.85:
		var row := clampi(int((p.x - BRIDGE2_START_X) / LENGTH), 0, ROWS2 - 1)
		var side := 0 if p.z < END_PLATFORM_Z else 1
		if side != safe2[row]:
			break_tile(tiles2[row][side])
	elif not done and p.x > FINAL_X and p.y > -0.5 and absf(p.z - END_PLATFORM_Z) < 2.5:
		done = true
		completed.emit()

func trigger_flicker(duration: float) -> void:
	flicker_time = maxf(flicker_time, duration)
	flicker_phase = 0.0

func _process(delta: float) -> void:
	if not player or room_lights.is_empty():
		return
	var p := to_local(player.global_position)
	var player_in_room := p.x > -6.0 and p.x < 24.0 and p.z < 5.0 and p.z > -29.0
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

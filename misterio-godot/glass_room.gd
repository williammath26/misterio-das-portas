extends Node3D

signal fell
signal completed

const ROWS := 6
const LENGTH := 1.3
const START := Vector3(0, 0.05, 2.2)

var player: CharacterBody3D
var tiles: Array = []   # tiles[fileira][lado]
var safe: Array = []
var falling := false
var done := false
var room_lights: Array[OmniLight3D] = []
var flicker_countdown := 4.0
var flicker_time := 0.0
var flicker_phase := 0.0

func build(main: Node) -> void:
	var stone: Material = main.material("teto", 0.5)
	main.box(self, Vector3(0, -0.1, 2.0), Vector3(3.0, 0.2, 3.0), stone)
	main.box(self, Vector3(0, -0.1, -8.8), Vector3(3.0, 0.2, 3.0), stone)

	for row in ROWS:
		var pair: Array = []
		for side in 2:
			pair.append(make_tile(Vector3(-0.65 if side == 0 else 0.65, -0.06, 0.5 - LENGTH * (row + 0.5))))
		tiles.append(pair)

	for z in [2.0, -3.5, -9.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 2.8, z)
		light.light_color = Color(0.45, 0.8, 0.9)
		light.light_energy = 0.8
		light.omni_range = 7.0
		add_child(light)
		room_lights.append(light)
	shuffle()

func make_tile(pos: Vector3) -> Node3D:
	var tile := StaticBody3D.new()
	tile.position = pos
	add_child(tile)
	var size := Vector3(1.1, 0.12, LENGTH - 0.08)

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	tile.add_child(shape)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.85, 0.95, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.emission_enabled = true
	glass.emission = Color(0.04, 0.12, 0.15)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = glass
	tile.add_child(mesh)

	# rachaduras: a pista de que a placa vai quebrar
	var cracks := Node3D.new()
	cracks.name = "Cracks"
	cracks.position.y = 0.065
	tile.add_child(cracks)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.85, 0.95, 1.0, 0.45)
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 5:
		var line := MeshInstance3D.new()
		var line_mesh := BoxMesh.new()
		line_mesh.size = Vector3(0.28 + 0.07 * (i % 3), 0.004, 0.012)
		line.mesh = line_mesh
		line.material_override = white
		var angle := i * 1.3
		line.position = Vector3(cos(angle), 0, -sin(angle)) * 0.16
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
	if absf(p.x) > 20.0:
		return # o jogador não está nesta sala
	if p.y < -6.0:
		restart()
		fell.emit()
		return
	if falling:
		return
	if p.y < 0.2 and p.z < 0.5 and p.z > 0.5 - ROWS * LENGTH and absf(p.x) < 1.2:
		var row := clampi(int((0.5 - p.z) / LENGTH), 0, ROWS - 1)
		var side := 0 if p.x < 0.0 else 1
		if side != safe[row]:
			trigger_flicker(0.7)
			var tile: StaticBody3D = tiles[row][side]
			tile.visible = false
			tile.collision_layer = 0
			player.collision_mask = 0
			falling = true
	elif not done and p.z < -7.6 and p.y > -0.5 and absf(p.x) < 1.5:
		done = true
		completed.emit()


# Oscilações breves nas luminárias deixam a travessia menos previsível,
# sem prejudicar a leitura das placas ou a jogabilidade.
func trigger_flicker(duration: float) -> void:
	flicker_time = maxf(flicker_time, duration)
	flicker_phase = 0.0

func _process(delta: float) -> void:
	if not player or room_lights.is_empty():
		return
	var p := to_local(player.global_position)
	var player_in_room := absf(p.x) < 4.0 and p.z < 4.0 and p.z > -11.0
	if not player_in_room:
		for light in room_lights:
			light.light_energy = 0.8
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
			light.light_energy = 0.8 * pulse
	else:
		for light in room_lights:
			light.light_energy = 0.8

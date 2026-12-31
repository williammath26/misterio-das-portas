extends Node3D

signal completed
signal notice(text: String)

const SIZE := 9
const CELL := 2.6
const HEIGHT := 3.0
const START := Vector3(0, 0.05, -1.3)
const START_CELL := Vector2i(4, 0)
const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var player: CharacterBody3D
var main_ref: Node
var links := {}
var has_key := false
var key_node: Area3D
var exit_door: Node3D
var lamps: Array[OmniLight3D] = []
var time := 0.0

func build(main: Node) -> void:
	main_ref = main
	generate()

	var wood: Material = main.material("lambri", 1.0)
	var paper: Material = main.material("papel", 0.4)
	var width := SIZE * CELL
	var middle := Vector3(0, 0, -width / 2.0)
	main.box(self, middle + Vector3(0, -0.1, 0), Vector3(width + 0.3, 0.2, width + 0.3), main.material("piso", 0.8))
	main.box(self, middle + Vector3(0, HEIGHT + 0.1, 0), Vector3(width + 0.3, 0.2, width + 0.3), main.material("teto", 0.5))

	for c in SIZE:
		for r in SIZE:
			var cell := Vector2i(c, r)
			var center := cell_center(cell)
			if not linked(cell, cell + Vector2i(0, 1)):
				wall(center + Vector3(0, 0, -CELL / 2.0), false, wood, paper)
			if not linked(cell, cell + Vector2i(1, 0)):
				wall(center + Vector3(CELL / 2.0, 0, 0), true, wood, paper)
			if r == 0:
				wall(center + Vector3(0, 0, CELL / 2.0), false, wood, paper)
			if c == 0:
				wall(center + Vector3(-CELL / 2.0, 0, 0), true, wood, paper)

	place_doors()
	place_key_and_batteries()

	for cell in [Vector2i(4, 0), Vector2i(1, 2), Vector2i(7, 2), Vector2i(4, 4), Vector2i(1, 6), Vector2i(7, 6), Vector2i(3, 8), Vector2i(6, 8)]:
		var lamp := OmniLight3D.new()
		lamp.position = cell_center(cell) + Vector3(0, 2.6, 0)
		lamp.light_color = Color(1.0, 0.55, 0.3)
		lamp.light_energy = 0.7
		lamp.omni_range = 5.0
		add_child(lamp)
		lamps.append(lamp)

func cell_center(cell: Vector2i) -> Vector3:
	return Vector3((cell.x - 4) * CELL, 0, -(cell.y + 0.5) * CELL)

func inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < SIZE and cell.y >= 0 and cell.y < SIZE

func linked(a: Vector2i, b: Vector2i) -> bool:
	return links.has(a) and links[a].has(b)

func connect_cells(a: Vector2i, b: Vector2i) -> void:
	if not links.has(a):
		links[a] = []
	if not links.has(b):
		links[b] = []
	links[a].append(b)
	links[b].append(a)

# Cava o labirinto: todo ponto é alcançável. Diferente a cada partida.
func generate() -> void:
	var visited := {START_CELL: true}
	var stack: Array[Vector2i] = [START_CELL]
	while not stack.is_empty():
		var current: Vector2i = stack.back()
		var options: Array[Vector2i] = []
		for step in STEPS:
			var next: Vector2i = current + step
			if inside(next) and not visited.has(next):
				options.append(next)
		if options.is_empty():
			stack.pop_back()
			continue
		var chosen: Vector2i = options.pick_random()
		connect_cells(current, chosen)
		visited[chosen] = true
		stack.append(chosen)
	# alguns atalhos, para não ficar cansativo
	var added := 0
	while added < 5:
		var a := Vector2i(randi() % SIZE, randi() % SIZE)
		var b: Vector2i = a + STEPS[randi() % 4]
		if inside(b) and not linked(a, b):
			connect_cells(a, b)
			added += 1

func distances(from: Vector2i) -> Dictionary:
	var result := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for next in links[current]:
			if not result.has(next):
				result[next] = result[current] + 1
				queue.append(next)
	return result

func wall(pos: Vector3, along_z: bool, wood: Material, paper: Material) -> void:
	var length := CELL + 0.25
	var low := Vector3(0.25, 1.0, length) if along_z else Vector3(length, 1.0, 0.25)
	var high := Vector3(0.24, HEIGHT - 1.0, length - 0.01) if along_z else Vector3(length - 0.01, HEIGHT - 1.0, 0.24)
	main_ref.box(self, pos + Vector3(0, 0.5, 0), low, wood)
	main_ref.box(self, pos + Vector3(0, 1.0 + (HEIGHT - 1.0) / 2.0, 0), high, paper)

func farthest(from: Vector2i, only_last_row: bool) -> Vector2i:
	var found := distances(from)
	var best := from
	var best_distance := -1
	for cell in found:
		if only_last_row and cell.y != SIZE - 1:
			continue
		if found[cell] > best_distance:
			best = cell
			best_distance = found[cell]
	return best

func place_doors() -> void:
	var back: Node3D = main_ref.build_door(Vector3(0, 0, -0.19), PI, false, self)
	back.set("title", "Voltar ao corredor")
	back.set("action", main_ref.travel.bind(back, Vector3(0, 0.05, -9.0), -PI / 2.0))

func place_key_and_batteries() -> void:
	var key_cell := farthest(START_CELL, false)
	var exit_cell := farthest(key_cell, true)

	exit_door = main_ref.build_door(cell_center(exit_cell) + Vector3(0, 0, -CELL / 2.0 + 0.19), 0.0, false, self)
	exit_door.set("title", "Porta trancada: ache a chave")
	exit_door.set("locked", true)

	create_key(cell_center(key_cell) + Vector3(0, 1.0, 0))

	var dead_ends: Array[Vector2i] = []
	for cell in links:
		if links[cell].size() == 1 and cell != key_cell and cell != exit_cell and cell != START_CELL:
			dead_ends.append(cell)
	dead_ends.shuffle()
	for i in mini(3, dead_ends.size()):
		main_ref.create_battery_pickup(self, cell_center(dead_ends[i]) + Vector3(0, 0.3, 0), 60.0)

func create_key(pos: Vector3) -> void:
	key_node = Area3D.new()
	key_node.position = pos
	var trigger := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.8
	trigger.shape = sphere
	key_node.add_child(trigger)

	var gold: StandardMaterial3D = main_ref.flat(Color(1.0, 0.75, 0.2))
	gold.metallic = 0.8
	gold.emission_enabled = true
	gold.emission = Color(0.8, 0.55, 0.1)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.07
	torus.outer_radius = 0.13
	ring.mesh = torus
	ring.rotation.x = PI / 2.0
	ring.position.y = 0.17
	ring.material_override = gold
	key_node.add_child(ring)
	for part in [[Vector3(0, -0.08, 0), Vector3(0.05, 0.3, 0.04)], [Vector3(0.07, -0.19, 0), Vector3(0.1, 0.04, 0.04)], [Vector3(0.06, -0.11, 0), Vector3(0.08, 0.04, 0.04)]]:
		var piece := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		piece.mesh = mesh
		piece.position = part[0]
		piece.material_override = gold
		key_node.add_child(piece)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.75, 0.25)
	glow.light_energy = 0.6
	glow.omni_range = 2.2
	key_node.add_child(glow)
	add_child(key_node)
	key_node.body_entered.connect(_on_key_touched)

func _on_key_touched(body: Node3D) -> void:
	if body != player or has_key:
		return
	has_key = true
	key_node.queue_free()
	exit_door.set("locked", false)
	exit_door.set("title", "Sair do labirinto")
	exit_door.set("action", _on_exit)
	notice.emit("VOCÊ PEGOU A CHAVE! Agora encontre a porta.")

func _on_exit() -> void:
	completed.emit()
	main_ref.travel(exit_door, Vector3(0, 0.05, -9.0), -PI / 2.0)

func _process(delta: float) -> void:
	if not player:
		return
	var p := to_local(player.global_position)
	if absf(p.x) > 14.0 or p.z > 2.0 or p.z < -26.0:
		return
	time += delta
	if is_instance_valid(key_node):
		key_node.rotation.y += delta * 1.5
	# só as luzes próximas ficam ligadas (limite do renderizador Mobile)
	for i in lamps.size():
		var lamp: OmniLight3D = lamps[i]
		lamp.visible = lamp.position.distance_to(p) < 10.0
		lamp.light_energy = 0.7 + sin(time * 7.0 + i) * sin(time * 2.1 + i * 3) * 0.3

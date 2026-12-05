extends Node3D
## Deterministic chunk terrain. Visited chunks are regenerated from the same seed;
## chest state is stored locally so opened chests stay opened between sessions.
signal chest_nearby(chest: Node3D)
const CHUNK_SIZE := 16.0
const RESOLUTION := 8
const VIEW_RADIUS := 2
const WORLD_SEED := 731942
const SAVE_PATH := "user://isekai_world.cfg"
var noise := FastNoiseLite.new()
var loaded: Dictionary = {}
var opened_chests: Dictionary = {}
var save_data := ConfigFile.new()
var player: Node3D

func _ready() -> void:
	noise.seed = WORLD_SEED
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.018
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.48
	save_data.load(SAVE_PATH)
	opened_chests = save_data.get_value("world", "opened_chests", {})

func update_around(target: Node3D) -> void:
	player = target
	var center := Vector2i(floori(target.global_position.x / CHUNK_SIZE), floori(target.global_position.z / CHUNK_SIZE))
	for z in range(center.y - VIEW_RADIUS, center.y + VIEW_RADIUS + 1):
		for x in range(center.x - VIEW_RADIUS, center.x + VIEW_RADIUS + 1):
			var key := Vector2i(x, z)
			if not loaded.has(key):
				loaded[key] = _make_chunk(key)
	var remove_keys: Array = []
	for key in loaded:
		if absi(key.x - center.x) > VIEW_RADIUS + 1 or absi(key.y - center.y) > VIEW_RADIUS + 1:
			remove_keys.append(key)
	for key in remove_keys:
		loaded[key].queue_free()
		loaded.erase(key)

func height_at(x: float, z: float) -> float:
	return _height(x, z)

func _height(x: float, z: float) -> float:
	var broad := noise.get_noise_2d(x, z) * 5.0
	var detail := noise.get_noise_2d(x * 2.8 + 100.0, z * 2.8 - 70.0) * 0.9
	return broad + detail

func _make_chunk(coord: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [coord.x, coord.y]
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(RESOLUTION):
		for x in range(RESOLUTION):
			var x0 := float(coord.x) * CHUNK_SIZE + float(x) / RESOLUTION * CHUNK_SIZE
			var x1 := float(coord.x) * CHUNK_SIZE + float(x + 1) / RESOLUTION * CHUNK_SIZE
			var z0 := float(coord.y) * CHUNK_SIZE + float(z) / RESOLUTION * CHUNK_SIZE
			var z1 := float(coord.y) * CHUNK_SIZE + float(z + 1) / RESOLUTION * CHUNK_SIZE
			var a := Vector3(x0, _height(x0,z0), z0)
			var b := Vector3(x0, _height(x0,z1), z1)
			var c := Vector3(x1, _height(x1,z0), z0)
			var d := Vector3(x1, _height(x1,z1), z1)
			_add_triangle(st, a, b, c)
			_add_triangle(st, c, b, d)
	st.generate_normals()
	var mesh := st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	mesh.surface_set_material(0, material)
	var body := StaticBody3D.new()
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	root.add_child(body)
	_add_chunk_props(root, coord)
	return root

func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		var n := noise.get_noise_2d(v.x * 0.65 + 300.0, v.z * 0.65 + 300.0)
		var grass := Color("#527d43").lerp(Color("#78924b"), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		if v.y > 2.8:
			grass = Color("#777b80").lerp(Color("#aaa69b"), clampf((v.y - 2.8) / 4.0, 0.0, 1.0))
		st.set_color(grass)
		st.add_vertex(v)

func _add_chunk_props(root: Node3D, coord: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, 0, coord.y) + Vector3i(WORLD_SEED, 0, WORLD_SEED))
	for i in range(5):
		var x := float(coord.x) * CHUNK_SIZE + rng.randf_range(1.0, CHUNK_SIZE - 1.0)
		var z := float(coord.y) * CHUNK_SIZE + rng.randf_range(1.0, CHUNK_SIZE - 1.0)
		var at := Vector3(x, _height(x,z), z)
		if Vector2(x,z).length() < 9.0:
			continue
		if rng.randf() < 0.72:
			_tree(root, at, rng)
		else:
			_rock(root, at, rng)
	if rng.randf() < 0.42:
		var cx := float(coord.x) * CHUNK_SIZE + rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var cz := float(coord.y) * CHUNK_SIZE + rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		_chest(root, Vector3(cx, _height(cx,cz), cz), "%d_%d" % [coord.x, coord.y])
	if rng.randf() < 0.48:
		var mx := float(coord.x) * CHUNK_SIZE + rng.randf_range(4.0, CHUNK_SIZE - 4.0)
		var mz := float(coord.y) * CHUNK_SIZE + rng.randf_range(4.0, CHUNK_SIZE - 4.0)
		_mob(root, Vector3(mx, _height(mx,mz) + 0.45, mz), rng)

func _tree(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var tree := Node3D.new()
	tree.position = at
	root.add_child(tree)
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.25
	trunk_mesh.height = 1.5
	trunk.mesh = trunk_mesh
	trunk.position.y = 0.75
	trunk.material_override = _mat(Color("#76513a"))
	tree.add_child(trunk)
	for j in range(3):
		var crown := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.8 - j * 0.08
		sphere.height = 1.35
		crown.mesh = sphere
		crown.position = Vector3(0.0, 1.55 + j * 0.42, 0.0)
		crown.material_override = _mat([Color("#4d8b58"), Color("#65a66b"), Color("#82b875")][j])
		tree.add_child(crown)

func _rock(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var rock := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = rng.randf_range(0.35, 0.75)
	sphere.height = sphere.radius * 1.45
	rock.mesh = sphere
	rock.position = at + Vector3(0, sphere.radius * 0.45, 0)
	rock.scale = Vector3(1.3, 0.8, 1.0)
	rock.material_override = _mat(Color("#777d78"))
	root.add_child(rock)

func _chest(root: Node3D, at: Vector3, chunk_id: String) -> void:
	var id := "chest_" + chunk_id
	var chest := Node3D.new()
	chest.name = id
	chest.position = at
	chest.set_meta("chest_id", id)
	chest.set_meta("opened", bool(opened_chests.get(id, false)))
	chest.add_to_group("world_chests")
	root.add_child(chest)
	var base := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.55, 0.62)
	base.mesh = box
	base.position.y = 0.28
	base.material_override = _mat(Color("#86542f"))
	chest.add_child(base)
	var lid := MeshInstance3D.new()
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(0.94, 0.2, 0.66)
	lid.mesh = lid_mesh
	lid.position.y = 0.64
	lid.material_override = _mat(Color("#c18a43"))
	chest.add_child(lid)
	var band := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.13, 0.6, 0.69)
	band.mesh = band_mesh
	band.position.y = 0.38
	band.material_override = _mat(Color("#e4c77b"))
	chest.add_child(band)
	if bool(chest.get_meta("opened")):
		lid.rotation.x = deg_to_rad(-65.0)

func mark_chest_open(chest: Node3D) -> void:
	var id: String = chest.get_meta("chest_id", "")
	if id.is_empty():
		return
	opened_chests[id] = true
	save_data.set_value("world", "opened_chests", opened_chests)
	save_data.save(SAVE_PATH)
	chest.set_meta("opened", true)
	if chest.get_child_count() > 1:
		(chest.get_child(1) as MeshInstance3D).rotation.x = deg_to_rad(-65.0)

func _mob(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var mob := Node3D.new()
	mob.name = "Criatura"
	mob.position = at
	mob.set_meta("hp", 20)
	mob.set_meta("mob_kind", "slime")
	mob.add_to_group("hostile")
	root.add_child(mob)
	var body := MeshInstance3D.new()
	var blob := SphereMesh.new()
	blob.radius = 0.48
	blob.height = 0.78
	body.mesh = blob
	body.scale = Vector3(1.15, 0.82, 1.0)
	body.material_override = _mat([Color("#78d6a0"), Color("#91c7ef"), Color("#d6a2ec")][rng.randi_range(0,2)])
	mob.add_child(body)
	for x in [-0.16, 0.16]:
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.055
		eye_mesh.height = 0.09
		eye.mesh = eye_mesh
		eye.position = Vector3(x, 0.08, -0.39)
		eye.material_override = _mat(Color("#25313b"))
		mob.add_child(eye)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.92
	return m

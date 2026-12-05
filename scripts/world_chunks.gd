extends Node3D
## Smooth, deterministic terrain chunks with batched vegetation and persistent loot.
signal chest_nearby(chest: Node3D)

const CHUNK_SIZE := 24
const VIEW_RADIUS := 1
const WORLD_SEED := 731942
const SAVE_PATH := "user://isekai_world.cfg"
const TERRAIN_STEPS := 20

var noise := FastNoiseLite.new()
var detail_noise := FastNoiseLite.new()
var ridge_noise := FastNoiseLite.new()
var loaded: Dictionary = {}
var opened_chests: Dictionary = {}
var save_data := ConfigFile.new()

func _ready() -> void:
	noise.seed = WORLD_SEED
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.010
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.52
	detail_noise.seed = WORLD_SEED + 91
	detail_noise.frequency = 0.055
	detail_noise.fractal_octaves = 3
	ridge_noise.seed = WORLD_SEED + 317
	ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridge_noise.frequency = 0.006
	ridge_noise.fractal_octaves = 3
	save_data.load(SAVE_PATH)
	opened_chests = save_data.get_value("world", "opened_chests", {})

func update_around(target: Node3D) -> void:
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
	var broad := noise.get_noise_2d(x, z) * 6.2
	var detail := detail_noise.get_noise_2d(x, z) * 0.72
	var ridge := 1.0 - absf(ridge_noise.get_noise_2d(x, z))
	var mountain := pow(maxf(0.0, ridge - 0.48), 2.0) * 10.0
	return broad + detail + mountain

func _make_chunk(coord: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "TerrainChunk_%d_%d" % [coord.x, coord.y]
	root.position = Vector3(coord.x * CHUNK_SIZE, 0.0, coord.y * CHUNK_SIZE)
	add_child(root)
	_build_terrain(root, coord)
	_add_chunk_props(root, coord)
	return root

func _build_terrain(root: Node3D, coord: Vector2i) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell_size := float(CHUNK_SIZE) / float(TERRAIN_STEPS)
	for z in range(TERRAIN_STEPS + 1):
		for x in range(TERRAIN_STEPS + 1):
			var lx := float(x) * cell_size
			var lz := float(z) * cell_size
			var wx := float(coord.x * CHUNK_SIZE) + lx
			var wz := float(coord.y * CHUNK_SIZE) + lz
			var p00 := Vector3(lx, height_at(wx, wz), lz)
			if x == TERRAIN_STEPS or z == TERRAIN_STEPS:
				continue
			var lx1 := float(x + 1) * cell_size
			var lz1 := float(z + 1) * cell_size
			var p10 := Vector3(lx1, height_at(float(coord.x * CHUNK_SIZE) + lx1, wz), lz)
			var p01 := Vector3(lx, height_at(wx, float(coord.y * CHUNK_SIZE) + lz1), lz1)
			var p11 := Vector3(lx1, height_at(float(coord.x * CHUNK_SIZE) + lx1, float(coord.y * CHUNK_SIZE) + lz1), lz1)
			var tint := _ground_color(roundi(wx), roundi(wz))
			_add_triangle(st, p00, p01, p10, tint)
			_add_triangle(st, p10, p01, p11, tint)
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null:
		return
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void fragment() {
	vec2 p = world_pos.xz * 1.65;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float n = hash21(cell);
	float broad = sin(world_pos.x * 0.17 + sin(world_pos.z * 0.13)) * 0.5 + 0.5;
	float blade = smoothstep(0.46, 0.0, abs(f.x - (0.35 + 0.22 * n + 0.08 * sin(f.y * 9.0 + n * 6.28))));
	float fleck = step(0.91, hash21(cell + 17.0));
	vec3 deep = vec3(0.075, 0.19, 0.075);
	vec3 grass = vec3(0.19, 0.36, 0.105);
	vec3 light_grass = vec3(0.34, 0.47, 0.16);
	vec3 col = mix(deep, grass, 0.52 + broad * 0.22 + (n - 0.5) * 0.2);
	col = mix(col, light_grass, blade * 0.48);
	col = mix(col, vec3(0.43, 0.40, 0.20), fleck * 0.18);
	ALBEDO = col;
	ROUGHNESS = 0.96;
}
"""
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	root.add_child(body)

func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	st.set_color(tint)
	st.add_vertex(a)
	st.set_color(tint)
	st.add_vertex(b)
	st.set_color(tint)
	st.add_vertex(c)

func _ground_color(x: int, z: int) -> Color:
	var n := noise.get_noise_2d(float(x) * 0.7 + 31.0, float(z) * 0.7 - 17.0)
	var elevation := height_at(float(x), float(z))
	var low := Color("#385b3d")
	var high := Color("#789052")
	var color := low.lerp(high, clampf(n * 0.5 + 0.5, 0.0, 1.0))
	if elevation > 5.0:
		color = color.lerp(Color("#9a916f"), clampf((elevation - 5.0) / 9.0, 0.0, 0.48))
	var fleck := detail_noise.get_noise_2d(x * 2.7, z * 2.7)
	return color.lerp(Color("#9a875e"), 0.16 if fleck > 0.58 else 0.0)

func _add_chunk_props(root: Node3D, coord: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, 0, coord.y) + Vector3i(WORLD_SEED, 0, WORLD_SEED))
	var tree_paths := [
		"res://assets/nature/CommonTree_1.gltf",
		"res://assets/nature/CommonTree_2.gltf",
		"res://assets/nature/CommonTree_3.gltf",
		"res://assets/nature/CommonTree_4.gltf",
		"res://assets/nature/CommonTree_5.gltf",
		"res://assets/nature/Pine_1.gltf",
		"res://assets/nature/Pine_2.gltf",
		"res://assets/nature/Pine_3.gltf",
		"res://assets/nature/TwistedTree_1.gltf"
	]
	var rock_paths := [
		"res://assets/nature/Rock_Medium_1.gltf",
		"res://assets/nature/Rock_Medium_2.gltf",
		"res://assets/nature/Rock_Medium_3.gltf"
	]
	var bush_scene := load("res://assets/nature/Bush_Common.gltf") as PackedScene
	var fern_scene := load("res://assets/nature/Fern_1.gltf") as PackedScene
	for i in range(4):
		var x := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
		var z := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
		var world_x := coord.x * CHUNK_SIZE + x
		var world_z := coord.y * CHUNK_SIZE + z
		if Vector2(world_x, world_z).length() < 10.0:
			continue
		var tree_scene := load(tree_paths[rng.randi_range(0, tree_paths.size() - 1)]) as PackedScene
		if tree_scene != null:
			var tree := tree_scene.instantiate() as Node3D
			tree.position = Vector3(x, height_at(world_x, world_z), z)
			var tree_scale := rng.randf_range(1.18, 1.42)
			tree.scale = Vector3.ONE * tree_scale
			tree.rotation.y = rng.randf_range(0.0, TAU)
			tree.name = "QuaterniusTree"
			root.add_child(tree)
		if rng.randf() < 0.36:
			var rock_scene := load(rock_paths[rng.randi_range(0, rock_paths.size() - 1)]) as PackedScene
			if rock_scene != null:
				var rock := rock_scene.instantiate() as Node3D
				rock.position = Vector3(x + rng.randf_range(-2.0, 2.0), height_at(world_x, world_z), z + rng.randf_range(-2.0, 2.0))
				rock.scale = Vector3.ONE * rng.randf_range(0.45, 0.82)
				rock.rotation.y = rng.randf_range(0.0, TAU)
				root.add_child(rock)
		if rng.randf() < 0.34:
			var foliage_scene: PackedScene = bush_scene if rng.randf() < 0.58 else fern_scene
			if foliage_scene != null:
				var foliage := foliage_scene.instantiate() as Node3D
				foliage.position = Vector3(x + rng.randf_range(-2.5, 2.5), height_at(world_x, world_z), z + rng.randf_range(-2.5, 2.5))
				foliage.scale = Vector3.ONE * rng.randf_range(0.55, 0.9)
				foliage.rotation.y = rng.randf_range(0.0, TAU)
				root.add_child(foliage)

	# Small grass clumps add ground detail without filling the camera view.
	var grass_paths := [
		"res://assets/nature/Grass_Common_Short.gltf",
		"res://assets/nature/Grass_Wispy_Short.gltf"
	]
	for i in range(42):
		var gx := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
		var gz := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
		var gwx := coord.x * CHUNK_SIZE + gx
		var gwz := coord.y * CHUNK_SIZE + gz
		if Vector2(gwx, gwz).length() < 8.0:
			continue
		var grass_scene := load(grass_paths[rng.randi_range(0, grass_paths.size() - 1)]) as PackedScene
		if grass_scene != null:
			var grass := grass_scene.instantiate() as Node3D
			grass.position = Vector3(gx, height_at(gwx, gwz), gz)
			grass.scale = Vector3.ONE * rng.randf_range(0.72, 1.0)
			grass.rotation.y = rng.randf_range(0.0, TAU)
			root.add_child(grass)
	if rng.randf() < 0.32:
		var x := rng.randf_range(2.0, CHUNK_SIZE - 2.0)
		var z := rng.randf_range(2.0, CHUNK_SIZE - 2.0)
		_chest(root, Vector3(x, height_at(coord.x * CHUNK_SIZE + x, coord.y * CHUNK_SIZE + z), z), "%d_%d" % [coord.x, coord.y])
	if rng.randf() < 0.34:
		var x := rng.randf_range(2.0, CHUNK_SIZE - 2.0)
		var z := rng.randf_range(2.0, CHUNK_SIZE - 2.0)
		_mob(root, Vector3(x, height_at(coord.x * CHUNK_SIZE + x, coord.y * CHUNK_SIZE + z), z), rng)

func _add_multimesh(root: Node3D, mesh: Mesh, transforms: Array[Transform3D], base_color: Color, node_name: String, colors: Array[Color] = []) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	var material := StandardMaterial3D.new()
	material.albedo_color = base_color
	material.vertex_color_use_as_albedo = not colors.is_empty()
	material.roughness = 0.9
	instance.material_override = material
	root.add_child(instance)

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	node.material_override = material
	parent.add_child(node)
	return node

func _chest(root: Node3D, at: Vector3, chunk_id: String) -> Node3D:
	var id := "chest_" + chunk_id
	var chest := Node3D.new()
	chest.name = id
	chest.position = at
	chest.set_meta("chest_id", id)
	chest.set_meta("opened", bool(opened_chests.get(id, false)))
	chest.add_to_group("world_chests")
	root.add_child(chest)
	_box(chest, Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.72), Color("#80502d"))
	_box(chest, Vector3(0, 0.66, 0), Vector3(0.96, 0.18, 0.78), Color("#bd853e"))
	_box(chest, Vector3(0, 0.42, -0.39), Vector3(0.16, 0.42, 0.06), Color("#f0cf76"))
	if bool(chest.get_meta("opened")):
		chest.get_child(1).rotation.x = deg_to_rad(-65.0)
	return chest

func mark_chest_open(chest: Node3D) -> void:
	var id: String = chest.get_meta("chest_id", "")
	if id.is_empty():
		return
	opened_chests[id] = true
	save_data.set_value("world", "opened_chests", opened_chests)
	save_data.save(SAVE_PATH)
	chest.set_meta("opened", true)
	if chest.get_child_count() > 1:
		chest.get_child(1).rotation.x = deg_to_rad(-65.0)

func _mob(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var mob := Node3D.new()
	mob.name = "Criatura"
	mob.position = at + Vector3(0, 0.42, 0)
	mob.set_meta("hp", 24)
	mob.add_to_group("hostile")
	root.add_child(mob)
	_box(mob, Vector3(0, 0.1, 0), Vector3(0.82, 0.78, 0.82), [Color("#72d6a0"), Color("#83c9f1"), Color("#c49bea")][rng.randi_range(0, 2)])
	for x in [-0.17, 0.17]:
		var eye := _box(mob, Vector3(x, 0.18, -0.42), Vector3(0.09, 0.12, 0.04), Color("#172b32"))
		eye.material_override = StandardMaterial3D.new()
		eye.material_override.albedo_color = Color("#172b32")

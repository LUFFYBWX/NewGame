extends Node3D
## Deterministic block-world chunks with solid voxel terrain and persistent chest state.
signal chest_nearby(chest: Node3D)

const CHUNK_SIZE := 16
const VIEW_RADIUS := 2
const WORLD_SEED := 731942
const SAVE_PATH := "user://isekai_world.cfg"
const BLOCK := 1.0

var noise := FastNoiseLite.new()
var loaded: Dictionary = {}
var opened_chests: Dictionary = {}
var save_data := ConfigFile.new()

func _ready() -> void:
	noise.seed = WORLD_SEED
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.025
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.48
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
	return float(round(noise.get_noise_2d(x, z) * 3.0))

func _make_chunk(coord: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "VoxelChunk_%d_%d" % [coord.x, coord.y]
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(CHUNK_SIZE):
		for x in range(CHUNK_SIZE):
			var wx := coord.x * CHUNK_SIZE + x
			var wz := coord.y * CHUNK_SIZE + z
			var h := int(height_at(wx, wz))
			var top := float(h)
			var grass := _block_color(wx, wz, Color("#4f963f"), Color("#72b84d"))
			var dirt := Color("#805333")
			var stone := Color("#777b80")
			_face(st, Vector3(wx,top+0.5,wz), Vector3.RIGHT, Vector3.UP, grass)
			_face(st, Vector3(wx,top+0.5,wz), Vector3.BACK, Vector3.UP, grass)
			_face(st, Vector3(wx,top+0.5,wz), Vector3.LEFT, Vector3.UP, grass)
			_face(st, Vector3(wx,top+0.5,wz), Vector3.FORWARD, Vector3.UP, grass)
			for side in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				var nh := int(height_at(wx + side.x, wz + side.y))
				if nh < h:
					var face_color := dirt if h > -2 else stone
					var normal := Vector3(side.x,0,side.y)
					var center := Vector3(wx, (float(h+nh)*0.5), wz)
					var tangent := Vector3(-side.y,0,side.x)
					_quad(st, center - tangent*0.5 + Vector3(0,0.5,0), center + tangent*0.5 + Vector3(0,0.5,0), center + tangent*0.5 + Vector3(0,-0.5,0), center - tangent*0.5 + Vector3(0,-0.5,0), face_color, normal)
	# Merge all block faces into one mesh and one collision surface per chunk.
	var mesh := st.commit()
	if mesh == null:
		return root
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	root.add_child(body)
	_add_chunk_props(root, coord)
	return root

func _face(st: SurfaceTool, center: Vector3, right: Vector3, up: Vector3, color: Color) -> void:
	var a := center - right*0.5 - up*0.5
	var b := center + right*0.5 - up*0.5
	var c := center + right*0.5 + up*0.5
	var d := center - right*0.5 + up*0.5
	var normal := right.cross(up).normalized()
	_quad(st,a,b,c,d,color,normal)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, normal: Vector3) -> void:
	for v in [a,b,c,a,c,d]:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(v)

func _block_color(x: int, z: int, a: Color, b: Color) -> Color:
	var n := noise.get_noise_2d(float(x)*4.1+82.0,float(z)*4.1-19.0)
	return a.lerp(b, clampf(n*0.5+0.5,0.0,1.0))

func _add_chunk_props(root: Node3D, coord: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x,0,coord.y) + Vector3i(WORLD_SEED,0,WORLD_SEED))
	for i in range(7):
		var x := coord.x * CHUNK_SIZE + rng.randi_range(1, CHUNK_SIZE-2)
		var z := coord.y * CHUNK_SIZE + rng.randi_range(1, CHUNK_SIZE-2)
		if Vector2(x,z).length() < 8.0:
			continue
		var at := Vector3(x, height_at(x,z)+0.5, z)
		if rng.randf() < 0.68:
			_tree(root,at,rng)
		else:
			_rock(root,at,rng)
	if rng.randf() < 0.35:
		var x := coord.x * CHUNK_SIZE + rng.randi_range(2,CHUNK_SIZE-3)
		var z := coord.y * CHUNK_SIZE + rng.randi_range(2,CHUNK_SIZE-3)
		var chest := _chest(root,Vector3(x,height_at(x,z)+0.5,z),"%d_%d" % [coord.x,coord.y])
		if chest != null:
			pass
	if rng.randf() < 0.38:
		var x := coord.x * CHUNK_SIZE + rng.randi_range(2,CHUNK_SIZE-3)
		var z := coord.y * CHUNK_SIZE + rng.randi_range(2,CHUNK_SIZE-3)
		_mob(root,Vector3(x,height_at(x,z)+0.5,z),rng)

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

func _tree(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var tree := Node3D.new()
	tree.position = at
	root.add_child(tree)
	var trunk_height := rng.randi_range(3,5)
	for y in range(trunk_height):
		_box(tree,Vector3(0,y+0.5,0),Vector3(0.72,1.0,0.72),Color("#765037"))
	for layer in range(3):
		var radius := 2-layer*0.35
		for x in range(-2,3):
			for z in range(-2,3):
				if absf(x)+absf(z) <= 3 and rng.randf() > 0.12:
					_box(tree,Vector3(x*0.72,trunk_height+layer*0.72,z*0.72),Vector3(0.78,0.78,0.78),[Color("#286b3b"),Color("#347f42"),Color("#4b984d")][layer])
	_box(tree,Vector3(0,trunk_height+2.0,0),Vector3(0.72,0.72,0.72),Color("#3d8745"))

func _rock(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var rock := Node3D.new()
	rock.position = at
	root.add_child(rock)
	for i in range(rng.randi_range(2,4)):
		_box(rock,Vector3(rng.randf_range(-0.35,0.35),rng.randf_range(0.1,0.45),rng.randf_range(-0.35,0.35)),Vector3(rng.randf_range(0.45,0.85),rng.randf_range(0.35,0.7),rng.randf_range(0.45,0.85)),Color("#747d82"))

func _chest(root: Node3D, at: Vector3, chunk_id: String) -> Node3D:
	var id := "chest_" + chunk_id
	var chest := Node3D.new()
	chest.name = id
	chest.position = at
	chest.set_meta("chest_id",id)
	chest.set_meta("opened",bool(opened_chests.get(id,false)))
	chest.add_to_group("world_chests")
	root.add_child(chest)
	_box(chest,Vector3(0,0.3,0),Vector3(0.9,0.6,0.72),Color("#80502d"))
	_box(chest,Vector3(0,0.66,0),Vector3(0.96,0.18,0.78),Color("#bd853e"))
	_box(chest,Vector3(0,0.42,-0.39),Vector3(0.16,0.42,0.06),Color("#f0cf76"))
	if bool(chest.get_meta("opened")):
		chest.get_child(1).rotation.x = deg_to_rad(-65.0)
	return chest

func mark_chest_open(chest: Node3D) -> void:
	var id: String = chest.get_meta("chest_id","")
	if id.is_empty():
		return
	opened_chests[id] = true
	save_data.set_value("world","opened_chests",opened_chests)
	save_data.save(SAVE_PATH)
	chest.set_meta("opened",true)
	if chest.get_child_count() > 1:
		chest.get_child(1).rotation.x = deg_to_rad(-65.0)

func _mob(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var mob := Node3D.new()
	mob.name = "Criatura"
	mob.position = at + Vector3(0,0.42,0)
	mob.set_meta("hp",24)
	mob.add_to_group("hostile")
	root.add_child(mob)
	_box(mob,Vector3(0,0.1,0),Vector3(0.82,0.78,0.82),[Color("#72d6a0"),Color("#83c9f1"),Color("#c49bea")][rng.randi_range(0,2)])
	for x in [-0.17,0.17]:
		var eye := _box(mob,Vector3(x,0.18,-0.42),Vector3(0.09,0.12,0.04),Color("#172b32"))
		eye.material_override = StandardMaterial3D.new()
		eye.material_override.albedo_color = Color("#172b32")


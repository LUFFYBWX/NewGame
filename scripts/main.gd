extends Node3D

const LOOT := [
	{"name": "Galho antigo", "rarity": "Comum", "weight": 6000, "color": Color("#b9a58a")},
	{"name": "Essência verde", "rarity": "Incomum", "weight": 2500, "color": Color("#65d68a")},
	{"name": "Anel do aventureiro", "rarity": "Raro", "weight": 1000, "color": Color("#58a9ff")},
	{"name": "Lâmina rúnica", "rarity": "Épico", "weight": 350, "color": Color("#bd79ff")},
	{"name": "Coração de dragão", "rarity": "Lendário", "weight": 120, "color": Color("#ffb347")},
	{"name": "Núcleo celestial", "rarity": "Mítico", "weight": 25, "color": Color("#ff68b7")},
	{"name": "Relíquia divina", "rarity": "Divino", "weight": 5, "color": Color("#fff18a")}
]

var player: CharacterBody3D
var chest: Node3D
var slime: Node3D
var mobile_direction := Vector2.ZERO
var chest_opened := false
var inventory: Array[String] = []
var status_label: Label
var inventory_label: Label
var open_button: Button
var world_time := 0.0

func _ready() -> void:
	_build_world()
	_build_player()
	_build_chest()
	_build_slime()
	_build_hud()
	_update_hud()

func _physics_process(delta: float) -> void:
	world_time += delta
	if not is_instance_valid(player):
		return
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	direction += mobile_direction
	direction = direction.limit_length()
	var forward := -player.global_transform.basis.z
	var right := player.global_transform.basis.x
	var movement := right * direction.x + forward * -direction.y
	movement.y = 0.0
	if movement.length() > 0.01:
		movement = movement.normalized()
		player.velocity.x = movement.x * 5.0
		player.velocity.z = movement.z * 5.0
		player.rotation.y = atan2(-movement.x, -movement.z)
	else:
		player.velocity.x = move_toward(player.velocity.x, 0.0, 18.0 * delta)
		player.velocity.z = move_toward(player.velocity.z, 0.0, 18.0 * delta)
	player.velocity.y -= 18.0 * delta
	player.move_and_slide()
	if is_instance_valid(slime):
		var to_player: Vector3 = player.global_position - slime.global_position
		to_player.y = 0.0
		if to_player.length() > 2.0 and to_player.length() < 13.0:
			slime.global_position += to_player.normalized() * delta * 1.2
		slime.position.y = 0.55 + sin(world_time * 3.0) * 0.08
	_update_chest_button()

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b7c9d9")
	environment.ambient_light_energy = 0.65
	env.environment = environment
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var ground_mesh := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(80.0, 1.0, 80.0)
	ground_mesh.mesh = plane
	ground_mesh.position.y = -0.5
	ground_mesh.material_override = _material(Color("#477d48"))
	ground.add_child(ground_mesh)
	var ground_collision := CollisionShape3D.new()
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(80.0, 1.0, 80.0)
	ground_collision.shape = ground_shape
	ground_collision.position.y = -0.5
	ground.add_child(ground_collision)
	add_child(ground)

	_add_tower(Vector3(0, 0, -13))
	for p in [Vector3(-8,0,-7), Vector3(9,0,-10), Vector3(-12,0,5), Vector3(12,0,6), Vector3(-5,0,13), Vector3(7,0,14), Vector3(17,0,-1), Vector3(-17,0,-2)]:
		_add_tree(p)

func _add_tower(at: Vector3) -> void:
	var tower := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.6
	mesh.bottom_radius = 2.1
	mesh.height = 8.0
	tower.mesh = mesh
	tower.position = at + Vector3(0, 4, 0)
	tower.material_override = _material(Color("#777d88"))
	add_child(tower)
	var roof := MeshInstance3D.new()
	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.0
	roof_mesh.bottom_radius = 2.0
	roof_mesh.height = 2.0
	roof.mesh = roof_mesh
	roof.position = at + Vector3(0, 9, 0)
	roof.material_override = _material(Color("#783f43"))
	add_child(roof)

func _add_tree(at: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 2.0
	trunk.mesh = trunk_mesh
	trunk.position = at + Vector3(0, 1, 0)
	trunk.material_override = _material(Color("#62452f"))
	add_child(trunk)
	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.15
	crown_mesh.height = 2.1
	crown.mesh = crown_mesh
	crown.position = at + Vector3(0, 2.35, 0)
	crown.material_override = _material(Color("#2f6844"))
	add_child(crown)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0, 1.1, 5)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.8
	body.mesh = capsule
	body.material_override = _material(Color("#e4d1ad"))
	player.add_child(body)
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.8
	collider.shape = shape
	player.add_child(collider)
	var camera_pivot := Node3D.new()
	camera_pivot.position = Vector3(0, 2.3, 0)
	player.add_child(camera_pivot)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 3.4, 8.5)
	camera.rotation_degrees = Vector3(-19, 0, 0)
	camera.current = true
	camera_pivot.add_child(camera)
	add_child(player)

func _build_chest() -> void:
	chest = Node3D.new()
	chest.name = "TreasureChest"
	chest.position = Vector3(3, 0, -1)
	var base := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.35, 0.8, 0.9)
	base.mesh = box
	base.position.y = 0.42
	base.material_override = _material(Color("#8a542b"))
	chest.add_child(base)
	var lid := MeshInstance3D.new()
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(1.4, 0.22, 0.95)
	lid.mesh = lid_mesh
	lid.position.y = 0.94
	lid.material_override = _material(Color("#d69b35"))
	chest.add_child(lid)
	var lock := MeshInstance3D.new()
	var lock_mesh := BoxMesh.new()
	lock_mesh.size = Vector3(0.22, 0.28, 0.08)
	lock.mesh = lock_mesh
	lock.position = Vector3(0, 0.68, -0.49)
	lock.material_override = _material(Color("#ffe28a"))
	chest.add_child(lock)
	add_child(chest)

func _build_slime() -> void:
	slime = Node3D.new()
	slime.name = "GreenSlime"
	slime.position = Vector3(-5, 0.55, -4)
	var blob := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.65
	sphere.height = 1.1
	blob.mesh = sphere
	blob.material_override = _material(Color("#55d887"))
	slime.add_child(blob)
	var eye_material := _material(Color("#183c2b"))
	for x in [-0.22, 0.22]:
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.07
		eye_mesh.height = 0.14
		eye.mesh = eye_mesh
		eye.position = Vector3(x, 0.12, -0.55)
		eye.material_override = eye_material
		slime.add_child(eye)
	add_child(slime)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var title := Label.new()
	title.text = "ISEKAI: REBIRTH"
	title.position = Vector2(24, 18)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#fff0c9"))
	root.add_child(title)

	status_label = Label.new()
	status_label.position = Vector2(26, 62)
	status_label.add_theme_font_size_override("font_size", 19)
	status_label.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(status_label)

	inventory_label = Label.new()
	inventory_label.position = Vector2(26, 102)
	inventory_label.size = Vector2(480, 90)
	inventory_label.add_theme_font_size_override("font_size", 16)
	inventory_label.add_theme_color_override("font_color", Color("#f2e7d1"))
	root.add_child(inventory_label)

	open_button = Button.new()
	open_button.text = "Abrir baú"
	open_button.position = Vector2(1040, 28)
	open_button.size = Vector2(205, 62)
	open_button.add_theme_font_size_override("font_size", 21)
	open_button.pressed.connect(_open_chest)
	root.add_child(open_button)

	var controls := GridContainer.new()
	controls.columns = 3
	controls.position = Vector2(28, 490)
	controls.size = Vector2(220, 190)
	controls.add_theme_constant_override("h_separation", 8)
	controls.add_theme_constant_override("v_separation", 8)
	root.add_child(controls)
	_add_spacer(controls)
	_add_direction_button(controls, "▲", Vector2.UP)
	_add_spacer(controls)
	_add_direction_button(controls, "◀", Vector2.LEFT)
	_add_direction_button(controls, "▼", Vector2.DOWN)
	_add_direction_button(controls, "▶", Vector2.RIGHT)

	var hint := Label.new()
	hint.text = "Explore o mundo e encontre tesouros"
	hint.position = Vector2(430, 670)
	hint.size = Vector2(500, 30)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", Color("#fff4dc"))
	root.add_child(hint)

func _add_spacer(parent: GridContainer) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(64, 54)
	parent.add_child(spacer)

func _add_direction_button(parent: GridContainer, caption: String, direction: Vector2) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(64, 54)
	button.add_theme_font_size_override("font_size", 25)
	button.button_down.connect(func(): mobile_direction = direction)
	button.button_up.connect(func(): mobile_direction = Vector2.ZERO)
	parent.add_child(button)

func _open_chest() -> void:
	if chest_opened:
		status_label.text = "Este baú já foi aberto."
		return
	if player.global_position.distance_to(chest.global_position) > 4.2:
		status_label.text = "Chegue mais perto do baú."
		return
	chest_opened = true
	var drop: Dictionary = _roll_loot()
	inventory.append(drop["name"])
	status_label.text = "DROP %s: %s" % [drop["rarity"].to_upper(), drop["name"]]
	status_label.add_theme_color_override("font_color", drop["color"])
	var lid := chest.get_child(1) as MeshInstance3D
	lid.rotation.x = deg_to_rad(-48)
	_update_hud()

func _roll_loot() -> Dictionary:
	var roll := randi_range(1, 10000)
	var total := 0
	for item in LOOT:
		total += int(item["weight"])
		if roll <= total:
			return item
	return LOOT[0]

func _update_hud() -> void:
	if inventory_label == null:
		return
	inventory_label.text = "Inventário (%d itens): %s" % [inventory.size(), str(inventory.slice(maxi(0, inventory.size() - 5)))]
	if inventory.is_empty():
		inventory_label.text = "Inventário vazio. Encontre um baú!"

func _update_chest_button() -> void:
	if not is_instance_valid(open_button) or chest_opened:
		return
	var nearby := player.global_position.distance_to(chest.global_position) <= 4.2
	open_button.disabled = not nearby
	open_button.text = "Abrir baú" if nearby else "Baú distante"

func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat

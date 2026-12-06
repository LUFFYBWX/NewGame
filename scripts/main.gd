extends Node3D

const LOOT := [
	{"name":"Galho antigo","rarity":"Comum","weight":6000,"kind":"Material","power":0,"color":Color("#b9a58a")},
	{"name":"Essência verde","rarity":"Incomum","weight":2500,"kind":"Consumível","power":20,"color":Color("#65d68a")},
	{"name":"Anel do aventureiro","rarity":"Raro","weight":1000,"kind":"Acessório","power":3,"color":Color("#58a9ff")},
	{"name":"Lâmina rúnica","rarity":"Épico","weight":350,"kind":"Arma","power":12,"color":Color("#bd79ff")},
	{"name":"Coração de dragão","rarity":"Lendário","weight":120,"kind":"Material","power":0,"color":Color("#ffb347")},
	{"name":"Núcleo celestial","rarity":"Mítico","weight":25,"kind":"Acessório","power":8,"color":Color("#ff68b7")},
	{"name":"Relíquia divina","rarity":"Divino","weight":5,"kind":"Arma","power":35,"color":Color("#fff18a")}
]

class VirtualJoystick extends Control:
	signal direction_changed(value: Vector2)
	var active := false
	var pointer := -1
	var axis := Vector2.ZERO
	var base_radius := 66.0
	var knob_radius := 27.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		queue_redraw()
	func _draw() -> void:
		var center := size * 0.5
		base_radius = minf(size.x, size.y) * 0.40
		draw_circle(center, base_radius, Color(0.035,0.045,0.06,0.58))
		draw_arc(center, base_radius, 0, TAU, 64, Color(0.85,0.78,0.62,0.7), 3.0)
		draw_circle(center + axis * (base_radius * 0.62), knob_radius, Color(0.78,0.67,0.48,0.92))
		draw_arc(center + axis * (base_radius * 0.62), knob_radius, 0, TAU, 48, Color(1,0.94,0.8,0.9), 2.0)
	func _gui_input(_event: InputEvent) -> void:
		pass

	func _update_axis(point: Vector2) -> void:
		base_radius = minf(size.x, size.y) * 0.40
		var offset := point - size * 0.5
		var deadzone := 0.12
		axis = (offset / base_radius).limit_length()
		if axis.length() < deadzone:
			axis = Vector2.ZERO
		else:
			axis = axis.normalized() * ((axis.length() - deadzone) / (1.0 - deadzone))
		direction_changed.emit(axis)
		queue_redraw()

var player: CharacterBody3D
var camera_pivot: Node3D
var camera_pitch := deg_to_rad(-24.0)
var camera_target_pitch := deg_to_rad(-24.0)
var camera_target_yaw := 0.0
var camera_pointer := -1
var move_pointer := -1
var camera_last_pos := Vector2.ZERO
var move_origin := Vector2.ZERO
var camera_dragging := false
var chest: Node3D
var slime: Node3D
var mobile_direction := Vector2.ZERO
var chest_opened := false
var inventory: Array = []
var equipped := {"Arma":null,"Acessório":null}
var selected_index := -1
var status_label: Label
var inventory_grid: GridContainer
var inventory_panel: PanelContainer
var inventory_info: Label
var equip_button: Button
var open_button: Button
var joystick: VirtualJoystick
var hp_label: Label
var world_time := 0.0
var world_chunks
var chunk_update_timer := 0.0
var nearest_chest: Node3D
var attack_button: Button
var hotbar_buttons: Array[Button] = []
var selected_hotbar := 0
var hp := 100
var attack_power := 5
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var walk_cycle := 0.0
var character_animation_player: AnimationPlayer
var character_skeleton: Skeleton3D
var character_idle_clip := ""
var character_walk_clip := ""
var camera_sensitivity := 0.0032
var camera_smoothing := 22.0

func _ready() -> void:
	randomize()
	_build_world()
	_build_player()
	world_chunks = preload("res://scripts/world_chunks.gd").new()
	world_chunks.name = "WorldChunks"
	add_child(world_chunks)
	world_chunks.update_around(player)
	# Aguarda a física registrar as colisões dos chunks antes de posicionar o personagem.
	await get_tree().physics_frame
	_place_player_on_ground()
	_build_hud()
	_refresh_inventory()
	_update_hud()

func _input(event: InputEvent) -> void:
	if inventory_panel != null and inventory_panel.visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if move_pointer == -1 and is_instance_valid(joystick) and touch.position.x < get_viewport().get_visible_rect().size.x * 0.48 and touch.position.y > get_viewport().get_visible_rect().size.y * 0.48:
				move_pointer = touch.index
				move_origin = touch.position
				_update_mobile_stick(touch.position)
			elif camera_pointer == -1 and _camera_touch_allowed(touch.position):
				camera_pointer = touch.index
				camera_last_pos = touch.position
				camera_dragging = true
		else:
			if touch.index == move_pointer:
				move_pointer = -1
				mobile_direction = Vector2.ZERO
				if is_instance_valid(joystick):
					joystick.axis = Vector2.ZERO
					joystick.queue_redraw()
			if touch.index == camera_pointer:
				camera_pointer = -1
				camera_dragging = false
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == move_pointer:
			_update_mobile_stick(drag.position)
		elif drag.index == camera_pointer:
			_rotate_camera(drag.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _camera_touch_allowed(event.position):
			camera_last_pos = event.position
			camera_dragging = true
		elif not event.pressed:
			camera_dragging = false
	elif event is InputEventMouseMotion and camera_dragging:
		_rotate_camera(event.position)

func _update_mobile_stick(viewport_position: Vector2) -> void:
	if not is_instance_valid(joystick):
		return
	# Usa o deslocamento do dedo desde o toque inicial, em coordenadas da tela.
	# Isso evita divergência entre CanvasLayer, escala da tela e retângulo do controle.
	var offset := (viewport_position - move_origin) / 78.0
	mobile_direction = offset.limit_length(1.0)
	if mobile_direction.length() < 0.10:
		mobile_direction = Vector2.ZERO
	joystick.axis = mobile_direction
	joystick.queue_redraw()

func _physics_process(delta: float) -> void:
	world_time += delta
	if not is_instance_valid(player):
		return
	var keyboard := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	var direction := (mobile_direction + keyboard).limit_length()
	if is_instance_valid(camera_pivot):
		var camera_weight := 1.0 - exp(-camera_smoothing * delta)
		camera_pivot.rotation.y = lerp_angle(camera_pivot.rotation.y, camera_target_yaw, camera_weight)
		camera_pitch = lerp(camera_pitch, camera_target_pitch, camera_weight)
		var active_camera := camera_pivot.get_child(0) as Camera3D
		if active_camera != null:
			active_camera.rotation.x = camera_pitch
	var cam_yaw := camera_pivot.rotation.y if is_instance_valid(camera_pivot) else 0.0
	var local_move := Vector3(direction.x, 0.0, direction.y)
	var movement := local_move.rotated(Vector3.UP, cam_yaw)
	var moving := movement.length() > 0.12
	if moving:
		movement = movement.normalized()
		player.velocity.x = movement.x * 4.2
		player.velocity.z = movement.z * 4.2
		var target_angle := atan2(-movement.x, -movement.z)
		player.rotation.y = lerp_angle(player.rotation.y, target_angle, minf(8.0 * delta, 1.0))
		walk_cycle += delta * 9.0
	else:
		player.velocity.x = move_toward(player.velocity.x,0,18*delta)
		player.velocity.z = move_toward(player.velocity.z,0,18*delta)
		walk_cycle = move_toward(walk_cycle, 0.0, delta * 5.0)
	if character_animation_player != null:
		var desired_clip := character_walk_clip if moving else character_idle_clip
		if not desired_clip.is_empty() and character_animation_player.current_animation != desired_clip:
			character_animation_player.play(desired_clip, 0.18)

	player.velocity.y -= 22.0 * delta
	player.floor_snap_length = 0.8
	player.safe_margin = 0.015
	var position_before_move := player.global_position
	player.move_and_slide()
	# A física do terreno controla o contato com o chão; não teleporta o jogador.
	_animate_character_skeleton(moving)
	if player.global_position.y < -30.0:
		player.global_position = Vector3(player.global_position.x, 3.0, player.global_position.z)
		player.velocity = Vector3.ZERO
	chunk_update_timer -= delta
	if chunk_update_timer <= 0.0 and is_instance_valid(world_chunks):
		world_chunks.update_around(player)
		chunk_update_timer = 0.35
	if is_instance_valid(slime):
		var chase: Vector3 = player.global_position - slime.global_position
		chase.y = 0
		if chase.length() > 1.7 and chase.length() < 18:
			slime.global_position += chase.normalized() * delta * 1.1
		slime.position.y = 0.62 + sin(world_time*3.2)*0.10
	_update_mobs(delta)
	_update_chest_button()


func _camera_touch_allowed(pos: Vector2) -> bool:
	var viewport_size := get_viewport().get_visible_rect().size
	# Keep the lower-left joystick and lower-right action buttons dedicated to their controls.
	if pos.x < viewport_size.x * 0.46:
		return false
	if pos.x > viewport_size.x * 0.70 and pos.y > viewport_size.y * 0.58:
		return false
	if pos.y < 105.0 and pos.x < 290.0:
		return false
	return true

func _rotate_camera(pos: Vector2) -> void:
	var delta_pos := pos - camera_last_pos
	camera_last_pos = pos
	if not is_instance_valid(camera_pivot):
		return
	camera_target_yaw = wrapf(camera_target_yaw - delta_pos.x * camera_sensitivity, -TAU, TAU)
	camera_target_pitch = clampf(camera_target_pitch - delta_pos.y * camera_sensitivity * 0.65, deg_to_rad(-38.0), deg_to_rad(-8.0))

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#253c60")
	sky_mat.sky_horizon_color = Color("#e6a875")
	sky_mat.ground_bottom_color = Color("#202b39")
	sky_mat.ground_horizon_color = Color("#a77b62")
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#b6c6e2")
	e.ambient_light_energy = 0.75
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-32,0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)


	_add_tower(Vector3(0,0,-20))

func _add_tower(at: Vector3) -> void:
	var tower := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius=2.1
	mesh.bottom_radius=2.8
	mesh.height=10
	tower.mesh=mesh
	tower.position=at+Vector3(0,5,0)
	tower.material_override=_mat(Color("#777b83"),0.9)
	add_child(tower)
	var roof := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius=0
	cone.bottom_radius=3.1
	cone.height=3.2
	roof.mesh=cone
	roof.position=at+Vector3(0,11.5,0)
	roof.material_override=_mat(Color("#653d48"))
	add_child(roof)
	for y in [3.0,6.0]:
		var window := MeshInstance3D.new()
		var w := BoxMesh.new()
		w.size=Vector3(0.65,1.0,0.15)
		window.mesh=w
		window.position=at+Vector3(0,y,2.16)
		window.material_override=_mat(Color("#f6c879"),0.3)
		add_child(window)

func _add_tree(at: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var t := CylinderMesh.new()
	t.top_radius=0.22
	t.bottom_radius=0.38
	t.height=3.1
	trunk.mesh=t
	trunk.position=at+Vector3(0,1.55,0)
	trunk.material_override=_mat(Color("#60432f"))
	add_child(trunk)
	for j in range(3):
		var crown := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius=randf_range(1.25,1.8)
		s.height=s.radius*1.8
		crown.mesh=s
		crown.position=at+Vector3(randf_range(-0.55,0.55),2.8+j*0.62,randf_range(-0.5,0.5))
		crown.material_override=_mat([Color("#294f3c"),Color("#356448"),Color("#47734a")][randi()%3])
		add_child(crown)

func _add_rock(at: Vector3) -> void:
	var rock := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius=randf_range(0.35,0.85)
	m.height=m.radius*1.25
	rock.mesh=m
	rock.position=at+Vector3(0,m.radius*0.45,0)
	rock.scale=Vector3(randf_range(0.8,1.4),0.75,randf_range(0.8,1.3))
	rock.material_override=_mat(Color("#62656a"))
	add_child(rock)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Aventureiro"
	player.position = Vector3(12, 12.0, 12)
	player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	player.up_direction = Vector3.UP
	player.floor_max_angle = deg_to_rad(52.0)
	var collider := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.31
	cap.height = 2.02
	collider.shape = cap
	collider.position.y = 1.01
	player.add_child(collider)

	var visual := Node3D.new()
	visual.name = "CharacterVisual"
	player.add_child(visual)

	# Personagem original estilizado: proporções de fantasia/anime, sem depender de um GLB externo.
	_build_procedural_hero(visual)

	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0, 1.45, 0)
	player.add_child(camera_pivot)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.0, 3.8)
	camera_pitch = deg_to_rad(-18.0)
	camera.rotation = Vector3(camera_pitch, 0, 0)
	camera.current = true
	camera.fov = 62
	camera_target_yaw = 0.0
	camera_target_pitch = camera_pitch
	camera_pivot.add_child(camera)
	add_child(player)

func _place_player_on_ground() -> void:
	if not is_instance_valid(player) or not is_instance_valid(world_chunks):
		return
	var origin := Vector3(player.global_position.x, world_chunks.height_at(player.global_position.x, player.global_position.z) + 18.0, player.global_position.z)
	var query := PhysicsRayQueryParameters3D.create(origin, origin - Vector3.UP * 40.0)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		player.global_position = hit.position + Vector3.UP * 0.055
	else:
		player.global_position.y = world_chunks.height_at(player.global_position.x, player.global_position.z) + 1.0
	player.velocity = Vector3.ZERO

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _build_procedural_hero(visual: Node3D) -> void:
	# Corpo pequeno, cabeça expressiva, cabelo em mechas, cachecol e roupa de aventureiro.
	visual.position.y = -0.02
	_capsule_part(visual, Vector3(0, 1.12, 0), 0.255, 0.72, Color("#315a83"))
	_part(visual, SphereMesh.new(), Vector3(0, 1.52, 0.015), Vector3(0.31, 0.25, 0.27), Color("#d9a36f"))
	# Cabeça e pescoço
	_capsule_part(visual, Vector3(0, 1.64, 0), 0.105, 0.24, Color("#e5b98e"))
	_part(visual, SphereMesh.new(), Vector3(0, 2.02, -0.015), Vector3(0.32, 0.38, 0.30), Color("#e5b98e"))
	# Cabelo castanho escuro, franja e mechas laterais
	_part(visual, SphereMesh.new(), Vector3(0, 2.16, 0.035), Vector3(0.36, 0.22, 0.34), Color("#392a2b"))
	_part(visual, SphereMesh.new(), Vector3(-0.22, 2.02, -0.015), Vector3(0.12, 0.22, 0.22), Color("#392a2b"))
	_part(visual, SphereMesh.new(), Vector3(0.22, 2.02, -0.015), Vector3(0.12, 0.22, 0.22), Color("#392a2b"))
	_part(visual, SphereMesh.new(), Vector3(-0.12, 2.11, -0.245), Vector3(0.14, 0.15, 0.12), Color("#493234"))
	_part(visual, SphereMesh.new(), Vector3(0.08, 2.12, -0.25), Vector3(0.16, 0.14, 0.12), Color("#493234"))
	# Olhos grandes e sobrancelhas, na frente do rosto (-Z)
	_part(visual, SphereMesh.new(), Vector3(-0.115, 2.015, -0.267), Vector3(0.043, 0.064, 0.025), Color("#f7f0dc"))
	_part(visual, SphereMesh.new(), Vector3(0.115, 2.015, -0.267), Vector3(0.043, 0.064, 0.025), Color("#f7f0dc"))
	_part(visual, SphereMesh.new(), Vector3(-0.108, 2.012, -0.29), Vector3(0.023, 0.045, 0.018), Color("#4a7890"))
	_part(visual, SphereMesh.new(), Vector3(0.122, 2.012, -0.29), Vector3(0.023, 0.045, 0.018), Color("#4a7890"))
	_part(visual, SphereMesh.new(), Vector3(-0.108, 2.012, -0.305), Vector3(0.010, 0.026, 0.012), Color("#17232d"))
	_part(visual, SphereMesh.new(), Vector3(0.122, 2.012, -0.305), Vector3(0.010, 0.026, 0.012), Color("#17232d"))
	# Cachecol vermelho e pequeno manto
	_part(visual, SphereMesh.new(), Vector3(0, 1.72, -0.015), Vector3(0.30, 0.105, 0.29), Color("#a94f50"))
	_part(visual, SphereMesh.new(), Vector3(0.12, 1.48, 0.20), Vector3(0.22, 0.42, 0.10), Color("#70445b"))
	# Cinto e fivela
	_part(visual, SphereMesh.new(), Vector3(0, 1.02, -0.012), Vector3(0.27, 0.07, 0.25), Color("#60432f"))
	_part(visual, BoxMesh.new(), Vector3(0, 1.02, -0.255), Vector3(0.11, 0.10, 0.035), Color("#e2bd72"))
	# Pernas articuladas e botas
	left_leg_pivot = _make_limb(visual, Vector3(-0.14, 0.78, 0), 0.105, 0.68, Color("#344052"))
	right_leg_pivot = _make_limb(visual, Vector3(0.14, 0.78, 0), 0.105, 0.68, Color("#344052"))
	_capsule_part(left_leg_pivot, Vector3(0, -0.29, -0.055), 0.115, 0.24, Color("#6b4938"))
	_capsule_part(right_leg_pivot, Vector3(0, -0.29, -0.055), 0.115, 0.24, Color("#6b4938"))
	# Braços com mangas e luvas
	left_arm_pivot = _make_limb(visual, Vector3(-0.32, 1.42, 0), 0.095, 0.57, Color("#315a83"))
	right_arm_pivot = _make_limb(visual, Vector3(0.32, 1.42, 0), 0.095, 0.57, Color("#315a83"))
	left_arm_pivot.rotation.z = deg_to_rad(-12.0)
	right_arm_pivot.rotation.z = deg_to_rad(12.0)
	_capsule_part(left_arm_pivot, Vector3(0, -0.27, -0.01), 0.082, 0.18, Color("#d9a36f"))
	_capsule_part(right_arm_pivot, Vector3(0, -0.27, -0.01), 0.082, 0.18, Color("#d9a36f"))

func _animate_character_skeleton(moving: bool) -> void:
	var swing := sin(walk_cycle) * (0.58 if moving else 0.0)
	var settle := 1.0 - exp(-12.0 * get_physics_process_delta_time())
	if is_instance_valid(left_leg_pivot):
		left_leg_pivot.rotation.x = lerp_angle(left_leg_pivot.rotation.x, swing, settle)
	if is_instance_valid(right_leg_pivot):
		right_leg_pivot.rotation.x = lerp_angle(right_leg_pivot.rotation.x, -swing, settle)
	if is_instance_valid(left_arm_pivot):
		left_arm_pivot.rotation.x = lerp_angle(left_arm_pivot.rotation.x, -swing * 0.72, settle)
	if is_instance_valid(right_arm_pivot):
		right_arm_pivot.rotation.x = lerp_angle(right_arm_pivot.rotation.x, swing * 0.72, settle)

func _make_limb(parent: Node3D, pivot_position: Vector3, radius: float, length: float, color: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_position
	parent.add_child(pivot)
	_capsule_part(pivot, Vector3(0, -length * 0.43, 0), radius, length, color)
	return pivot

func _capsule_part(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 12
	node.mesh = mesh
	node.position = pos
	node.material_override = _mat(color)
	parent.add_child(node)

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3, color: Color) -> void:
	if mesh is SphereMesh:
		(mesh as SphereMesh).radial_segments = 24
		(mesh as SphereMesh).rings = 16
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.position=pos
	node.scale=size
	node.material_override=_mat(color)
	parent.add_child(node)

func _build_chest() -> void:
	chest=Node3D.new()
	chest.position=Vector3(3,0,-2)
	_part(chest,BoxMesh.new(),Vector3(0,0.42,0),Vector3(1.35,0.8,0.9),Color("#70452c"))
	_part(chest,BoxMesh.new(),Vector3(0,0.91,0),Vector3(1.4,0.22,0.95),Color("#c18a3e"))
	_part(chest,BoxMesh.new(),Vector3(0,0.68,-0.49),Vector3(0.22,0.28,0.08),Color("#f3d27a"))
	add_child(chest)

func _build_slime() -> void:
	slime=Node3D.new()
	slime.position=Vector3(-6,0.6,-5)
	_part(slime,SphereMesh.new(),Vector3.ZERO,Vector3(1.15,0.9,1.0),Color("#52bd83"))
	for x in [-0.2,0.2]:
		_part(slime,SphereMesh.new(),Vector3(x,0.12,-0.46),Vector3(0.12,0.15,0.08),Color("#183b30"))
	add_child(slime)

func _build_hud() -> void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	var root:=Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	
	var top:=PanelContainer.new()
	top.position=Vector2(16,14)
	top.custom_minimum_size=Vector2(260,78)
	top.add_theme_stylebox_override("panel",_panel_style(Color(0.035,0.045,0.065,0.88),Color("#b89a62")))
	root.add_child(top)
	var top_col:=VBoxContainer.new()
	top.add_child(top_col)
	var title:=Label.new()
	title.text="ISEKAI  •  REBIRTH"
	title.add_theme_font_size_override("font_size",19)
	title.add_theme_color_override("font_color",Color("#f3d69b"))
	top_col.add_child(title)
	hp_label=Label.new()
	hp_label.text="♥  Vida  100 / 100     ⚔  Ataque  5"
	hp_label.add_theme_font_size_override("font_size",14)
	top_col.add_child(hp_label)

	status_label=Label.new()
	status_label.position=Vector2(18,104)
	status_label.add_theme_font_size_override("font_size",15)
	status_label.add_theme_color_override("font_color",Color("#fff0c9"))
	root.add_child(status_label)

	var bag:=Button.new()
	bag.text="Mochila"
	bag.position=Vector2(-145,18)
	bag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bag.size=Vector2(126,48)
	bag.pressed.connect(_toggle_inventory)
	root.add_child(bag)

	inventory_panel=PanelContainer.new()
	inventory_panel.set_anchors_preset(Control.PRESET_CENTER)
	inventory_panel.position=Vector2(-205,-190)
	inventory_panel.size=Vector2(410,380)
	inventory_panel.visible=false
	inventory_panel.add_theme_stylebox_override("panel",_panel_style(Color(0.045,0.055,0.075,0.97),Color("#c7a66b")))
	root.add_child(inventory_panel)
	var inv_col:=VBoxContainer.new()
	inv_col.add_theme_constant_override("separation",9)
	inventory_panel.add_child(inv_col)
	var inv_title:=Label.new()
	inv_title.text="MOCHILA  •  EQUIPAMENTO"
	inv_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	inv_title.add_theme_font_size_override("font_size",19)
	inv_title.add_theme_color_override("font_color",Color("#f3d69b"))
	inv_col.add_child(inv_title)
	var equip_info:=Label.new()
	equip_info.name="EquipmentInfo"
	equip_info.text="Arma: nenhuma   |   Acessório: nenhum"
	equip_info.add_theme_font_size_override("font_size",12)
	inv_col.add_child(equip_info)
	inventory_grid=GridContainer.new()
	inventory_grid.columns=4
	inventory_grid.size_flags_vertical=Control.SIZE_EXPAND_FILL
	inventory_grid.add_theme_constant_override("h_separation",7)
	inventory_grid.add_theme_constant_override("v_separation",7)
	inv_col.add_child(inventory_grid)
	inventory_info=Label.new()
	inventory_info.text="Selecione um item para ver detalhes."
	inventory_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	inv_col.add_child(inventory_info)
	equip_button=Button.new()
	equip_button.text="Equipar / usar item"
	equip_button.pressed.connect(_use_selected_item)
	inv_col.add_child(equip_button)
	var close:=Button.new()
	close.text="Fechar"
	close.pressed.connect(_toggle_inventory)
	inv_col.add_child(close)

	joystick=VirtualJoystick.new()
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.position=Vector2(24,-190)
	joystick.size=Vector2(176,176)
	joystick.z_index=5
	joystick.direction_changed.connect(func(v:Vector2): mobile_direction=v)
	root.add_child(joystick)

	open_button=Button.new()
	open_button.text="Baú"
	open_button.position=Vector2(-150,-92)
	open_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	open_button.size=Vector2(128,58)
	open_button.add_theme_font_size_override("font_size",18)
	open_button.pressed.connect(_open_chest)
	root.add_child(open_button)

	attack_button = Button.new()
	attack_button.text = "ATACAR"
	attack_button.position = Vector2(-150, -164)
	attack_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	attack_button.size = Vector2(128, 58)
	attack_button.add_theme_font_size_override("font_size", 18)
	attack_button.pressed.connect(_attack)
	root.add_child(attack_button)

	var hotbar := HBoxContainer.new()
	hotbar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hotbar.position = Vector2(0, -92)
	hotbar.size = Vector2(0, 54)
	hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar.add_theme_constant_override("separation", 6)
	root.add_child(hotbar)
	for i in range(5):
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(54, 50)
		slot.text = ["🗡", "🧪", "🛡", "🏹", "✦"][i]
		slot.add_theme_font_size_override("font_size", 20)
		slot.pressed.connect(func(): _select_hotbar(i))
		hotbar.add_child(slot)
		hotbar_buttons.append(slot)
	_refresh_hotbar()

	var hint:=Label.new()
	hint.text="Explore • Derrote monstros • Encontre relíquias"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.position=Vector2(0,-28)
	hint.size=Vector2(0,24)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size",13)
	hint.add_theme_color_override("font_color",Color("#f2dfbd"))
	root.add_child(hint)

func _toggle_inventory() -> void:
	inventory_panel.visible=not inventory_panel.visible
	if inventory_panel.visible:
		_refresh_inventory()

func _refresh_inventory() -> void:
	if inventory_grid==null:
		return
	for child in inventory_grid.get_children():
		child.queue_free()
	for i in range(16):
		var slot:=Button.new()
		slot.custom_minimum_size=Vector2(78,62)
		if i<inventory.size():
			var item:Dictionary=inventory[i]
			slot.text=item["name"]+"\n"+item["rarity"]
			slot.add_theme_color_override("font_color",item["color"])
		else:
			slot.text="—"
			slot.disabled=true
		slot.pressed.connect(func(): _select_item(i))
		inventory_grid.add_child(slot)
	var weapon_name="nenhuma" if equipped["Arma"]==null else equipped["Arma"]["name"]
	var acc_name="nenhum" if equipped["Acessório"]==null else equipped["Acessório"]["name"]
	inventory_panel.find_child("EquipmentInfo",true,false).text="Arma: %s   |   Acessório: %s" % [weapon_name,acc_name]
	_update_hud()

func _select_item(index:int) -> void:
	selected_index=index
	if index>=0 and index<inventory.size():
		var item:Dictionary=inventory[index]
		inventory_info.text="%s  •  %s\nTipo: %s   |   Poder: +%d" % [item["name"],item["rarity"],item["kind"],item["power"]]
		equip_button.disabled=item["kind"]=="Material"
	else:
		inventory_info.text="Selecione um item."
		equip_button.disabled=true

func _use_selected_item() -> void:
	if selected_index<0 or selected_index>=inventory.size():
		return
	var item:Dictionary=inventory[selected_index]
	if item["kind"]=="Consumível":
		hp=min(100,hp+int(item["power"]))
		inventory.remove_at(selected_index)
		status_label.text="Você usou %s e recuperou vida." % item["name"]
	elif item["kind"]=="Arma" or item["kind"]=="Acessório":
		equipped[item["kind"]]=item
		status_label.text="%s equipado." % item["name"]
	else:
		return
	selected_index=-1
	_refresh_inventory()
	_select_item(-1)

func _open_chest() -> void:
	if not is_instance_valid(nearest_chest):
		status_label.text = "Nenhum baú por perto."
		return
	if bool(nearest_chest.get_meta("opened", false)):
		status_label.text = "Este baú já foi aberto."
		return
	world_chunks.mark_chest_open(nearest_chest)
	var drop:Dictionary = _roll_loot().duplicate()
	inventory.append(drop)
	status_label.text = "DROP %s  •  %s" % [drop["rarity"].to_upper(), drop["name"]]
	status_label.add_theme_color_override("font_color", drop["color"])
	_refresh_inventory()

func _roll_loot() -> Dictionary:
	var roll:=randi_range(1,10000)
	var total:=0
	for item in LOOT:
		total+=int(item["weight"])
		if roll<=total:
			return item
	return LOOT[0]

func _update_chest_button() -> void:
	if not is_instance_valid(open_button):
		return
	nearest_chest = null
	var best_distance := 4.5
	for candidate in get_tree().get_nodes_in_group("world_chests"):
		if not is_instance_valid(candidate):
			continue
		var distance := player.global_position.distance_to(candidate.global_position)
		if distance < best_distance:
			best_distance = distance
			nearest_chest = candidate
	open_button.disabled = not is_instance_valid(nearest_chest) or bool(nearest_chest.get_meta("opened", false))
	open_button.text = "Abrir baú" if is_instance_valid(nearest_chest) else "Baú distante"

func _update_mobs(delta: float) -> void:
	for mob in get_tree().get_nodes_in_group("hostile"):
		if not is_instance_valid(mob):
			continue
		var offset: Vector3 = player.global_position - mob.global_position
		offset.y = 0.0
		if offset.length() > 1.5 and offset.length() < 12.0:
			mob.global_position += offset.normalized() * delta * 1.15
			mob.global_position.y = lerpf(mob.global_position.y, player.global_position.y + 0.35, delta * 2.0)

func _select_hotbar(index: int) -> void:
	selected_hotbar = index
	_refresh_hotbar()

func _refresh_hotbar() -> void:
	for i in range(hotbar_buttons.size()):
		var style := _panel_style(Color("#6e5738") if i == selected_hotbar else Color("#202a38"), Color("#f2d28b") if i == selected_hotbar else Color("#697487"))
		hotbar_buttons[i].add_theme_stylebox_override("normal", style)

func _attack() -> void:
	var target: Node3D
	var best := 3.4
	for mob in get_tree().get_nodes_in_group("hostile"):
		if not is_instance_valid(mob):
			continue
		var distance := player.global_position.distance_to(mob.global_position)
		if distance < best:
			best = distance
			target = mob
	if target == null:
		status_label.text = "Nenhuma criatura ao alcance."
		return
	var remaining := int(target.get_meta("hp", 20)) - attack_power
	target.set_meta("hp", remaining)
	if remaining <= 0:
		target.queue_free()
		status_label.text = "Criatura derrotada! + experiência"
	else:
		status_label.text = "Acertou! Vida do monstro: %d" % remaining

func _update_hud() -> void:
	if hp_label==null:
		return
	attack_power=5
	if equipped["Arma"]!=null:
		attack_power+=int(equipped["Arma"]["power"])
	if equipped["Acessório"]!=null:
		attack_power+=int(equipped["Acessório"]["power"])
	hp_label.text="♥  Vida  %d / 100     ⚔  Ataque  %d     Itens: %d" % [hp,attack_power,inventory.size()]

func _mat(color:Color, rough:float=0.85) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=rough
	return m

func _panel_style(bg:Color,border:Color) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=bg
	s.border_color=border
	s.set_border_width_all(2)
	s.set_corner_radius_all(14)
	s.content_margin_left=10
	s.content_margin_right=10
	s.content_margin_top=8
	s.content_margin_bottom=8
	return s

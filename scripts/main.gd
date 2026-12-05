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
		mouse_filter = Control.MOUSE_FILTER_STOP
		queue_redraw()
	func _draw() -> void:
		var center := size * 0.5
		draw_circle(center, base_radius, Color(0.035,0.045,0.06,0.58))
		draw_arc(center, base_radius, 0, TAU, 64, Color(0.85,0.78,0.62,0.7), 3.0)
		draw_circle(center + axis * 43.0, knob_radius, Color(0.78,0.67,0.48,0.92))
		draw_arc(center + axis * 43.0, knob_radius, 0, TAU, 48, Color(1,0.94,0.8,0.9), 2.0)
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and pointer == -1:
				pointer = event.index
				active = true
				_update_axis(event.position)
			elif not event.pressed and event.index == pointer:
				pointer = -1
				active = false
				axis = Vector2.ZERO
				direction_changed.emit(axis)
				queue_redraw()
		elif event is InputEventScreenDrag and event.index == pointer:
			_update_axis(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			active = event.pressed
			if active:
				_update_axis(event.position)
			else:
				axis = Vector2.ZERO
				direction_changed.emit(axis)
				queue_redraw()
		elif event is InputEventMouseMotion and active:
			_update_axis(event.position)
	func _update_axis(point: Vector2) -> void:
		axis = ((point - size * 0.5) / base_radius).limit_length()
		direction_changed.emit(axis)
		queue_redraw()

var player: CharacterBody3D
var camera_pivot: Node3D
var camera_pitch := -0.36
var camera_pointer := -1
var camera_last_pos := Vector2.ZERO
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

func _ready() -> void:
	randomize()
	_build_world()
	_build_player()
	world_chunks = preload("res://scripts/world_chunks.gd").new()
	world_chunks.name = "WorldChunks"
	add_child(world_chunks)
	world_chunks.update_around(player)
	player.global_position.y = world_chunks.height_at(player.global_position.x, player.global_position.z) + 1.45
	_build_hud()
	_refresh_inventory()
	_update_hud()

func _input(event: InputEvent) -> void:
	if inventory_panel != null and inventory_panel.visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if camera_pointer == -1 and _camera_touch_allowed(event.position):
				camera_pointer = event.index
				camera_last_pos = event.position
				camera_dragging = true
		elif event.index == camera_pointer:
			camera_pointer = -1
			camera_dragging = false
	elif event is InputEventScreenDrag and event.index == camera_pointer:
		_rotate_camera(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _camera_touch_allowed(event.position):
			camera_last_pos = event.position
			camera_dragging = true
		elif not event.pressed:
			camera_dragging = false
	elif event is InputEventMouseMotion and camera_dragging:
		_rotate_camera(event.position)

func _physics_process(delta: float) -> void:
	world_time += delta
	if not is_instance_valid(player):
		return
	var keyboard := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	var direction := (mobile_direction + keyboard).limit_length()
	var cam_yaw := camera_pivot.rotation.y if is_instance_valid(camera_pivot) else 0.0
	var local_move := Vector3(direction.x, 0.0, direction.y)
	var movement := local_move.rotated(Vector3.UP, cam_yaw)
	if movement.length() > 0.22:
		movement = movement.normalized()
		player.velocity.x = movement.x * 4.2
		player.velocity.z = movement.z * 4.2
		var target_angle := atan2(-movement.x, -movement.z)
		player.rotation.y = lerp_angle(player.rotation.y, target_angle, minf(8.0 * delta, 1.0))
	else:
		player.velocity.x = move_toward(player.velocity.x,0,18*delta)
		player.velocity.z = move_toward(player.velocity.z,0,18*delta)
	player.velocity.y -= 22.0 * delta
	player.floor_snap_length = 0.45
	player.safe_margin = 0.08
	player.move_and_slide()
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
	if pos.x < viewport_size.x * 0.43 and pos.y > viewport_size.y * 0.57:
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
	camera_pivot.rotation.y -= delta_pos.x * 0.0035
	camera_pitch = clampf(camera_pitch - delta_pos.y * 0.0030, deg_to_rad(-58.0), deg_to_rad(-8.0))
	var cam := camera_pivot.get_child(0) as Camera3D
	if cam != null:
		cam.rotation.x = camera_pitch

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

	var ground := StaticBody3D.new()
	var ground_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.1,0.1)
	ground_mesh.mesh = plane
	var shader := Shader.new()
	shader.code = """
	shader_type spatial;
	render_mode diffuse_burley;
	float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
	void fragment(){
		vec2 p=UV*vec2(110.0);
		float n=hash(floor(p*1.8));
		float fine=hash(floor(p*13.0));
		vec3 a=vec3(0.12,0.22,0.14);
		vec3 b=vec3(0.24,0.34,0.18);
		vec3 c=vec3(0.34,0.31,0.19);
		vec3 col=mix(a,b,smoothstep(0.25,0.8,n));
		col=mix(col,c,step(0.91,fine)*0.45);
		ALBEDO=col;
		ROUGHNESS=0.96;
	}
	"""
	var ground_mat := ShaderMaterial.new()
	ground_mat.shader = shader
	ground_mesh.material_override = ground_mat
	ground_mesh.position.y = -0.04
	ground.add_child(ground_mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2000.0,0.5,2000.0)
	collision.shape = shape
	collision.position.y = -12.0
	ground.add_child(collision)
	add_child(ground)

	_add_tower(Vector3(0,0,-20))
	for i in range(42):
		var angle := randf()*TAU
		var radius := randf_range(13,46)
		var p := Vector3(cos(angle)*radius,0,sin(angle)*radius)
		if Vector2(p.x,p.z).length() > 9 and p.distance_to(Vector3(0,0,-20)) > 8:
			_add_tree(p)
	for i in range(24):
		var x := randf_range(-45,45)
		var z := randf_range(-45,45)
		if absf(x)>5 or absf(z)>5:
			_add_rock(Vector3(x,0,z))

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
	player=CharacterBody3D.new()
	player.name="Aventureiro"
	player.position=Vector3(0,1.1,5)
	var collider:=CollisionShape3D.new()
	var cap:=CapsuleShape3D.new()
	cap.radius=0.38
	cap.height=1.8
	collider.shape=cap
	player.add_child(collider)
	_part(player,BoxMesh.new(),Vector3(0,0.0,0),Vector3(0.72,0.82,0.42),Color("#315b83"))
	_part(player,BoxMesh.new(),Vector3(0,0.12,-0.015),Vector3(0.76,0.38,0.45),Color("#416f9a"))
	_part(player,BoxMesh.new(),Vector3(0,-0.30,-0.02),Vector3(0.78,0.13,0.48),Color("#bd914c"))
	_part(player,BoxMesh.new(),Vector3(0,0.88,0),Vector3(0.48,0.48,0.46),Color("#d9a77e"))
	_part(player,BoxMesh.new(),Vector3(0,1.15,0.015),Vector3(0.52,0.20,0.5),Color("#49372d"))
	_part(player,BoxMesh.new(),Vector3(0,0.96,-0.24),Vector3(0.32,0.08,0.035),Color("#f2eee0"))
	_part(player,BoxMesh.new(),Vector3(-0.48,0.12,0),Vector3(0.25,0.72,0.28),Color("#d9a77e"))
	_part(player,BoxMesh.new(),Vector3(0.48,0.12,0),Vector3(0.25,0.72,0.28),Color("#d9a77e"))
	_part(player,BoxMesh.new(),Vector3(-0.20,-0.78,0),Vector3(0.30,0.72,0.34),Color("#344052"))
	_part(player,BoxMesh.new(),Vector3(0.20,-0.78,0),Vector3(0.30,0.72,0.34),Color("#344052"))
	_part(player,BoxMesh.new(),Vector3(-0.20,-1.15,-0.04),Vector3(0.34,0.18,0.48),Color("#4b3028"))
	_part(player,BoxMesh.new(),Vector3(0.20,-1.15,-0.04),Vector3(0.34,0.18,0.48),Color("#4b3028"))
	_part(player,BoxMesh.new(),Vector3(0.62,0.06,-0.24),Vector3(0.10,0.92,0.12),Color("#d8e0e7"))
	_part(player,BoxMesh.new(),Vector3(0.62,0.54,-0.24),Vector3(0.20,0.18,0.18),Color("#bd914c"))
	camera_pivot=Node3D.new()
	camera_pivot.name="CameraPivot"
	camera_pivot.position=Vector3(0,2.1,0)
	camera_pivot.rotation.y=0.0
	player.add_child(camera_pivot)
	var camera:=Camera3D.new()
	camera.position=Vector3(0,3.8,8.0)
	camera_pitch=deg_to_rad(-24.0)
	camera.rotation=Vector3(camera_pitch,0,0)
	camera.current=true
	camera.fov=72
	camera_pivot.add_child(camera)
	add_child(player)

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3, color: Color) -> void:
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
	joystick.position=Vector2(22,-176)
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.size=Vector2(150,150)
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

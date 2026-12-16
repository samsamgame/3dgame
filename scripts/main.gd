extends Node3D

var car_body: CharacterBody3D
var spring_arm: SpringArm3D
var debug_colliders: Array[MeshInstance3D] = []
var debug_visible: bool = false

var speed: float = 0.0
var max_speed: float = 22.0
var acceleration: float = 28.0
var turn_speed: float = 2.4

var input_gas: float = 0.0
var input_brake: float = 0.0
var input_left: float = 0.0
var input_right: float = 0.0

func _ready() -> void:
	_setup_environment()
	_build_solid_arena()
	_spawn_player_car()
	_build_mobile_hud()

func _setup_environment() -> void:
	# Ciel physique haute dynamique + reflets IBL + etalonnage ACES
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.28, 0.52)
	sky_mat.sky_horizon_color = Color(0.78, 0.84, 0.92)
	sky_mat.ground_bottom_color = Color(0.12, 0.13, 0.15)
	sky_mat.ground_horizon_color = Color(0.45, 0.48, 0.52)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.35

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Lumiere directionnelle unique avec ombres optimisees mobile
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)

func _build_solid_arena() -> void:
	# Sol solide (epaisseur 2m anti-tunneling)
	_create_solid_box(Vector3(0, -1.0, 0), Vector3(70, 2.0, 70), Vector3.ZERO, Color(0.16, 0.17, 0.20), 0.35)

	# 4 Murs exterieurs epais (1.5m d'epaisseur : impossible a traverser)
	_create_solid_box(Vector3(0, 1.5, -34.25), Vector3(70, 3.0, 1.5), Vector3.ZERO, Color(0.85, 0.22, 0.18), 0.2)
	_create_solid_box(Vector3(0, 1.5, 34.25), Vector3(70, 3.0, 1.5), Vector3.ZERO, Color(0.85, 0.22, 0.18), 0.2)
	_create_solid_box(Vector3(-34.25, 1.5, 0), Vector3(1.5, 3.0, 70), Vector3.ZERO, Color(0.20, 0.45, 0.85), 0.2)
	_create_solid_box(Vector3(34.25, 1.5, 0), Vector3(1.5, 3.0, 70), Vector3.ZERO, Color(0.20, 0.45, 0.85), 0.2)

	# Murs interieurs de slalom + tremplin incline
	_create_solid_box(Vector3(-12, 1.25, -8), Vector3(14, 2.5, 1.5), Vector3.ZERO, Color(0.92, 0.65, 0.12), 0.25)
	_create_solid_box(Vector3(12, 1.25, 8), Vector3(14, 2.5, 1.5), Vector3.ZERO, Color(0.92, 0.65, 0.12), 0.25)
	_create_solid_box(Vector3(0, 0.4, -18), Vector3(8, 1.0, 10), Vector3(16, 0, 0), Color(0.18, 0.72, 0.45), 0.3)

func _create_solid_box(pos: Vector3, size: Vector3, rot_deg: Vector3, color: Color, roughness: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
	add_child(body)

	# 1. Enveloppe physique (Collider solide)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	# 2. Apparence PBR
	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.25
	box_mesh.material = mat
	mesh_inst.mesh = box_mesh
	body.add_child(mesh_inst)

	# 3. Enveloppe visuelle Debug (filaire vert)
	var dbg := MeshInstance3D.new()
	var dbg_mesh := BoxMesh.new()
	dbg_mesh.size = size + Vector3(0.06, 0.06, 0.06)
	var dbg_mat := StandardMaterial3D.new()
	dbg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dbg_mat.albedo_color = Color(0.0, 1.0, 0.35, 0.35)
	dbg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dbg_mesh.material = dbg_mat
	dbg.mesh = dbg_mesh
	dbg.visible = false
	body.add_child(dbg)
	debug_colliders.append(dbg)

func _spawn_player_car() -> void:
	car_body = CharacterBody3D.new()
	car_body.position = Vector3(0, 0.5, 18)
	car_body.safe_margin = 0.08
	add_child(car_body)

	# Hitbox physique de la voiture (boite simple 60 FPS)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.7, 1.1, 3.4)
	col.shape = shape
	col.position = Vector3(0, 0.55, 0)
	car_body.add_child(col)

	# Chargement du maillage haute definition .glb
	var glb_path := "res://assets/models/ToyCar.glb"
	if ResourceLoader.exists(glb_path):
		var glb_scene: PackedScene = load(glb_path)
		var visual_model := glb_scene.instantiate()
		car_body.add_child(visual_model)
		_normalize_model_scale(visual_model, 3.2)

	# Camera sur bras articule anti-traversee de mur (SpringArm3D)
	spring_arm = SpringArm3D.new()
	spring_arm.position = Vector3(0, 1.6, 0)
	spring_arm.spring_length = 6.2
	var cam_shape := SphereShape3D.new()
	cam_shape.radius = 0.35
	spring_arm.shape = cam_shape
	car_body.add_child(spring_arm)

	var cam := Camera3D.new()
	cam.rotation_degrees = Vector3(-12, 0, 0)
	cam.current = true
	spring_arm.add_child(cam)

func _normalize_model_scale(model: Node3D, target_length: float) -> void:
	# Ajuste automatiquement l'echelle du .glb quelle que soit son unite d'origine
	var aabb := AABB()
	var first := true
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_aabb: AABB = child.get_aabb()
		if first:
			aabb = mesh_aabb
			first = false
		else:
			aabb = aabb.merge(mesh_aabb)
	var max_dim: float = max(aabb.size.x, max(aabb.size.y, aabb.size.z))
	if max_dim > 0.001:
		var factor: float = target_length / max_dim
		model.scale = Vector3.ONE * factor

func _physics_process(delta: float) -> void:
	var throttle := input_gas - input_brake
	if Input.is_action_pressed("ui_up"): throttle += 1.0
	if Input.is_action_pressed("ui_down"): throttle -= 1.0

	var steer := input_left - input_right
	if Input.is_action_pressed("ui_left"): steer += 1.0
	if Input.is_action_pressed("ui_right"): steer -= 1.0

	if abs(throttle) > 0.05:
		speed = move_toward(speed, throttle * max_speed, acceleration * delta)
	else:
		speed = move_toward(speed, 0.0, acceleration * 0.65 * delta)

	if abs(speed) > 0.4:
		var dir_sign := 1.0 if speed >= 0.0 else -1.0
		car_body.rotate_y(steer * turn_speed * dir_sign * delta)

	var forward := -car_body.global_transform.basis.z
	car_body.velocity.x = forward.x * speed
	car_body.velocity.z = forward.z * speed

	if not car_body.is_on_floor():
		car_body.velocity.y -= 18.0 * delta
	else:
		car_body.velocity.y = -0.1

	# Glisse contre les murs sans jamais les traverser
	car_body.move_and_slide()

func _build_mobile_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)

	# Bouton Debug Hitboxes en haut a gauche
	var dbg_btn := Button.new()
	dbg_btn.text = "DEBUG HITBOXES : OFF"
	dbg_btn.position = Vector2(24, 24)
	dbg_btn.custom_minimum_size = Vector2(230, 56)
	dbg_btn.pressed.connect(func():
		debug_visible = not debug_visible
		dbg_btn.text = "DEBUG HITBOXES : ON" if debug_visible else "DEBUG HITBOXES : OFF"
		for d in debug_colliders:
			d.visible = debug_visible
	)
	hud.add_child(dbg_btn)

	# Commandes tactiles pouce gauche (Gauche / Droite)
	_add_touch_pad(hud, "◀", Vector2(36, 560), Vector2(120, 120), func(p): input_left = 1.0 if p else 0.0)
	_add_touch_pad(hud, "▶", Vector2(176, 560), Vector2(120, 120), func(p): input_right = 1.0 if p else 0.0)

	# Commandes tactiles pouce droit (Frein / Gaz)
	_add_touch_pad(hud, "FREIN", Vector2(960, 560), Vector2(120, 120), func(p): input_brake = 1.0 if p else 0.0)
	_add_touch_pad(hud, "GAZ", Vector2(1100, 520), Vector2(140, 160), func(p): input_gas = 1.0 if p else 0.0)

func _add_touch_pad(parent: Node, label_txt: String, pos: Vector2, size: Vector2, callback: Callable) -> void:
	var btn := Button.new()
	btn.text = label_txt
	btn.position = pos
	btn.custom_minimum_size = size
	btn.button_down.connect(func(): callback.call(true))
	btn.button_up.connect(func(): callback.call(false))
	parent.add_child(btn)

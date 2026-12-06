extends Node3D

const VehicleScript = preload("res://scripts/vehicle_controller.gd")
const CameraRigScript = preload("res://scripts/camera_rig.gd")
const PRESETS := ["VERY LOW", "LOW", "MEDIUM", "HIGH", "ULTRA"]
const SCALES := [0.65, 0.75, 0.85, 0.95, 1.0]
const AUDIO_ROOT := "res://assets/audio/"

var car
var camera_rig
var world_environment: Environment
var sun: DirectionalLight3D
var gates: Array[Node3D] = []
var gate_index := 0
var started := false
var finished := false
var preset := 4
var held := {"left": false, "right": false, "drive": false, "brake": false}
var controls: Array[Button] = []
var title_panel: PanelContainer
var ending_panel: PanelContainer
var hud_panel: PanelContainer
var radio_panel: PanelContainer
var mission: Label
var speed: Label
var condition: Label
var preset_label: Label
var radio_speaker: Label
var radio_caption: Label
var ending_copy: Label
var voice_player: AudioStreamPlayer
var engine_audio: AudioStreamPlayer3D
var beacon: Node3D
var start_button: Button

func _ready() -> void:
	# This project is tuned around a stable 30 FPS ceiling, not an uncapped
	# benchmark spike. The render target is 1280x720 with the Compatibility renderer.
	Engine.max_fps = 30
	Engine.physics_ticks_per_second = 60
	_setup_input()
	_make_environment()
	_make_city()
	_make_gates()
	_make_vehicle()
	_make_ui()
	_set_preset(preset)

func _process(delta: float) -> void:
	if car == null:
		return
	var steer := Input.get_action_strength("right") - Input.get_action_strength("left")
	if held.left:
		steer -= 1.0
	if held.right:
		steer += 1.0
	var throttle := Input.get_action_strength("drive")
	var brake := Input.get_action_strength("brake")
	if held.drive:
		throttle = 1.0
	if held.brake:
		brake = 1.0
	car.set_controls(throttle, brake, clampf(steer, -1.0, 1.0))
	if engine_audio:
		engine_audio.pitch_scale = 0.78 + clampf(car.get_speed_kmh() / 140.0, 0.0, 1.0) * 0.72
	if started and not finished:
		_check_progress()
	if beacon:
		beacon.rotate_y(delta * 0.8)
	for gate in gates:
		if is_instance_valid(gate):
			gate.rotate_y(delta * 0.22)
	speed.text = "%03d KM/H" % int(car.get_speed_kmh())
	condition.text = "BODY CONDITION  %02d%%" % int(100.0 - car.get_damage())

func _setup_input() -> void:
	_key("drive", KEY_W)
	_key("drive", KEY_UP)
	_key("brake", KEY_S)
	_key("brake", KEY_DOWN)
	_key("left", KEY_A)
	_key("left", KEY_LEFT)
	_key("right", KEY_D)
	_key("right", KEY_RIGHT)

func _key(action: String, code: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = code
	InputMap.action_add_event(action, event)

func _make_environment() -> void:
	var node := WorldEnvironment.new()
	world_environment = Environment.new()
	world_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_environment.ambient_light_color = Color(0.43, 0.48, 0.61)
	world_environment.ambient_light_energy = 0.82
	world_environment.glow_enabled = true
	world_environment.glow_intensity = 0.28
	world_environment.fog_enabled = true
	world_environment.fog_light_color = Color(0.42, 0.31, 0.29)
	world_environment.fog_density = 0.00125
	if ResourceLoader.exists("res://assets/textures/afterlight_sky.png"):
		var sky := Sky.new()
		var sky_material := PanoramaSkyMaterial.new()
		sky_material.panorama = load("res://assets/textures/afterlight_sky.png")
		sky.sky_material = sky_material
		world_environment.sky = sky
		world_environment.background_mode = Environment.BG_SKY
	else:
		world_environment.background_mode = Environment.BG_COLOR
		world_environment.background_color = Color(0.035, 0.052, 0.095)
	node.environment = world_environment
	add_child(node)

	sun = DirectionalLight3D.new()
	sun.name = "LateDuskSun"
	sun.rotation_degrees = Vector3(-27.0, -34.0, 0.0)
	sun.light_color = Color(1.0, 0.72, 0.54)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 58.0
	add_child(sun)

	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(190, 1, 370)
	mesh.mesh = box
	mesh.position = Vector3(0, -0.55, -35)
	mesh.material_override = _mat(Color(0.085, 0.15, 0.14))
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.add_child(mesh)
	var shape := CollisionShape3D.new()
	var collider := BoxShape3D.new()
	collider.size = box.size
	shape.shape = collider
	shape.position = mesh.position
	ground.add_child(shape)
	add_child(ground)

func _make_city() -> void:
	# The road collision is one static body; all dressing is visual-only.
	_static_box(Vector3(18, 0.22, 300), Vector3(0, -0.01, -35), Color(0.13, 0.15, 0.20), true)
	var road_skin := MeshInstance3D.new()
	var road_plane := PlaneMesh.new()
	road_plane.size = Vector2(17.6, 299.0)
	road_skin.mesh = road_plane
	road_skin.position = Vector3(0, 0.108, -35)
	var road_material := _mat(Color(0.82, 0.85, 0.90))
	if ResourceLoader.exists("res://assets/textures/road_grain.png"):
		road_material.albedo_texture = load("res://assets/textures/road_grain.png")
		road_material.uv1_scale = Vector3(1.0, 1.0, 1.0)
	road_skin.material_override = road_material
	road_skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road_skin)

	for z in range(-178, 112, 12):
		_static_box(Vector3(0.16, 0.025, 4.4), Vector3(0, 0.115, z), Color(0.92, 0.77, 0.48), false)
	_static_box(Vector3(1.7, 0.12, 300), Vector3(-9.0, 0.035, -35), Color(0.68, 0.68, 0.64), false)
	_static_box(Vector3(1.7, 0.12, 300), Vector3(9.0, 0.035, -35), Color(0.68, 0.68, 0.64), false)

	# Procedural skyline: deterministic placement, low-poly silhouettes, and
	# a single instanced mesh for hundreds of warm window lights.
	seed(240612)
	var window_data: Array[Dictionary] = []
	var building_count := 0
	for z in range(-175, 105, 28):
		for side in [-1.0, 1.0]:
			building_count += 1
			var x := float(side) * randf_range(19.0, 30.0)
			var h := randf_range(13.0, 32.0)
			var dims := Vector3(randf_range(8.0, 12.5), h, randf_range(10.0, 18.0))
			var facade := Color(randf_range(0.13, 0.23), randf_range(0.18, 0.28), randf_range(0.27, 0.39))
			_static_box(dims, Vector3(x, h * 0.5, z + randf_range(-5.0, 5.0)), facade, false, true)
			var face_x := x - float(side) * (dims.x * 0.5 + 0.055)
			var floors := maxi(2, int(h / 3.2))
			for floor_index in range(1, floors):
				for column in range(3):
					if randf() > 0.22:
						var light_color := Color(1.0, randf_range(0.55, 0.83), randf_range(0.25, 0.54))
						window_data.append({
							"position": Vector3(face_x, float(floor_index) * 2.65, z + float(column - 1) * 3.1),
							"color": light_color
						})

	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3(0.07, 0.48, 0.72)
	var window_multi := MultiMesh.new()
	window_multi.transform_format = MultiMesh.TRANSFORM_3D
	window_multi.use_colors = true
	window_multi.mesh = window_mesh
	window_multi.instance_count = window_data.size()
	for i in range(window_data.size()):
		var item: Dictionary = window_data[i]
		window_multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, item["position"]))
		window_multi.set_instance_color(i, item["color"])
	var windows := MultiMeshInstance3D.new()
	windows.name = "InstancedWindowLights"
	windows.multimesh = window_multi
	var window_material := _mat(Color.WHITE)
	window_material.vertex_color_use_as_albedo = true
	window_material.emission_enabled = true
	window_material.emission = Color(1.0, 0.70, 0.36)
	window_material.emission_energy_multiplier = 0.55
	windows.material_override = window_material
	add_child(windows)

	# Waterfront on the east side gives the route a readable horizon.
	var water := MeshInstance3D.new()
	var water_plane := PlaneMesh.new()
	water_plane.size = Vector2(75, 320)
	water.mesh = water_plane
	water.position = Vector3(78, -0.12, -35)
	var water_material := _mat(Color(0.035, 0.13, 0.19))
	water_material.metallic = 0.24
	water_material.roughness = 0.24
	water.material_override = water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# A distant lighthouse gives the route a visual destination.
	_static_box(Vector3(3.0, 17.0, 3.0), Vector3(88, 8.5, -138), Color(0.72, 0.68, 0.57), false, true)
	_static_box(Vector3(4.0, 0.7, 4.0), Vector3(88, 17.35, -138), Color(0.12, 0.16, 0.21), false)
	var beacon_mesh := MeshInstance3D.new()
	var beacon_sphere := SphereMesh.new()
	beacon_sphere.radius = 0.72
	beacon_sphere.height = 1.44
	beacon_mesh.mesh = beacon_sphere
	beacon_mesh.position = Vector3(88, 18.25, -138)
	beacon_mesh.material_override = _emission(Color(1.0, 0.72, 0.34), 3.2)
	beacon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beacon_mesh)
	beacon = beacon_mesh

	for z in range(-160, 95, 24):
		for side in [-1.0, 1.0]:
			_static_box(Vector3(0.10, 5.2, 0.10), Vector3(side * 11.4, 2.6, z), Color(0.09, 0.12, 0.16), false)
	for z in range(-165, 90, 34):
		for side in [-1.0, 1.0]:
			var pole_x: float = float(side) * 12.0
			_static_box(Vector3(0.12, 7.0, 0.12), Vector3(pole_x, 3.5, z), Color(0.055, 0.075, 0.10), false)
			_static_box(Vector3(1.45, 0.10, 0.12), Vector3(pole_x - side * 0.62, 6.8, z), Color(0.055, 0.075, 0.10), false)
			var lamp := MeshInstance3D.new()
			var bulb := SphereMesh.new()
			bulb.radius = 0.16
			bulb.height = 0.32
			lamp.mesh = bulb
			lamp.position = Vector3(pole_x - side * 1.22, 6.68, z)
			lamp.material_override = _emission(Color(1.0, 0.72, 0.42), 1.15)
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lamp)

	_tree(14.5, -50)
	_tree(-14.5, -62)
	_tree(14.5, -125)
	_tree(-14.5, -137)

func _make_gates() -> void:
	for p in [Vector3(0, 2.1, 8), Vector3(0, 2.1, -48), Vector3(0, 2.1, -104)]:
		var gate := Node3D.new()
		gate.position = p
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.7
		torus.outer_radius = 1.88
		ring.mesh = torus
		ring.rotation_degrees.x = 90.0
		ring.material_override = _emission(Color(0.12, 0.78, 1.0), 1.6)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(ring)
		var arch_left := MeshInstance3D.new()
		var post := BoxMesh.new()
		post.size = Vector3(0.20, 4.3, 0.20)
		arch_left.mesh = post
		arch_left.position = Vector3(-2.5, 0.2, 0)
		arch_left.material_override = _mat(Color(0.12, 0.18, 0.24))
		arch_left.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(arch_left)
		var arch_right := arch_left.duplicate() as MeshInstance3D
		arch_right.position.x = 2.5
		gate.add_child(arch_right)
		add_child(gate)
		gates.append(gate)

	var finish := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(13, 0.12, 1.1)
	finish.mesh = mesh
	finish.position = Vector3(0, 0.22, -148)
	finish.material_override = _emission(Color(0.20, 0.84, 0.60), 1.3)
	finish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(finish)

func _make_vehicle() -> void:
	car = VehicleScript.new()
	car.name = "PlayerVehicle"
	car.position = Vector3(0, 0.92, 54)
	car.collision_layer = 2
	car.collision_mask = 1
	add_child(car)
	camera_rig = CameraRigScript.new()
	camera_rig.target = car
	camera_rig.position = Vector3(0, 3.2, 7.4)
	add_child(camera_rig)
	car.damage_changed.connect(_damage_changed)

	for x in [-0.58, 0.58]:
		var light := SpotLight3D.new()
		light.position = Vector3(x, 0.16, -1.88)
		light.spot_range = 34
		light.spot_angle = 48
		light.light_energy = 1.65
		light.light_color = Color(1, 0.86, 0.68)
		light.shadow_enabled = false
		car.add_child(light)

	if ResourceLoader.exists(AUDIO_ROOT + "engine_loop.wav"):
		engine_audio = AudioStreamPlayer3D.new()
		engine_audio.stream = load(AUDIO_ROOT + "engine_loop.wav")
		engine_audio.volume_db = -13
		car.add_child(engine_audio)
		engine_audio.play()

	voice_player = AudioStreamPlayer.new()
	voice_player.volume_db = -1.5
	voice_player.finished.connect(_on_voice_finished)
	add_child(voice_player)

func _make_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	title_panel = PanelContainer.new()
	title_panel.anchor_left = 0.5
	title_panel.anchor_right = 0.5
	title_panel.anchor_top = 0.5
	title_panel.anchor_bottom = 0.5
	title_panel.offset_left = -278
	title_panel.offset_right = 278
	title_panel.offset_top = -185
	title_panel.offset_bottom = 185
	title_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.92, 0.66, 0.30)))
	root.add_child(title_panel)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 11)
	title_panel.add_child(title_box)
	var eyebrow := Label.new()
	eyebrow.text = "A GREYHAVEN STORY  /  CHAPTER 01"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", Color(0.92, 0.68, 0.38))
	title_box.add_child(eyebrow)
	var title := Label.new()
	title.text = "AFTERLIGHT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0))
	title_box.add_child(title)
	var sub := Label.new()
	sub.text = "FIVE RUNS  •  ONE CITY THAT REFUSES TO GO QUIET"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.94, 0.70, 0.38))
	title_box.add_child(sub)
	var intro := Label.new()
	intro.text = "A storm has severed Greyhaven from the world.\nThree signal relays still have power. Reach them before the coast goes dark."
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 16)
	intro.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92))
	title_box.add_child(intro)
	var start := Button.new()
	start.text = "BEGIN  •  FIRST LIGHT"
	start.custom_minimum_size = Vector2(0, 52)
	start.pressed.connect(_start)
	title_box.add_child(start)

	hud_panel = PanelContainer.new()
	hud_panel.anchor_left = 0.02
	hud_panel.anchor_top = 0.025
	hud_panel.anchor_right = 0.39
	hud_panel.anchor_bottom = 0.19
	hud_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.24, 0.70, 0.84)))
	root.add_child(hud_panel)
	var hud := VBoxContainer.new()
	hud.add_theme_constant_override("separation", 3)
	hud_panel.add_child(hud)
	mission = Label.new()
	mission.text = "FIRST LIGHT  /  SIGNAL RELAY 1 OF 3"
	mission.add_theme_color_override("font_color", Color(0.96, 0.74, 0.42))
	hud.add_child(mission)
	speed = Label.new()
	speed.add_theme_font_size_override("font_size", 25)
	hud.add_child(speed)
	condition = Label.new()
	hud.add_child(condition)

	preset_label = Label.new()
	preset_label.anchor_left = 0.70
	preset_label.anchor_top = 0.025
	preset_label.anchor_right = 0.98
	preset_label.anchor_bottom = 0.075
	preset_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	preset_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.45))
	root.add_child(preset_label)
	var quality := Button.new()
	quality.text = "GRAPHICS  ▸"
	quality.anchor_left = 0.82
	quality.anchor_top = 0.09
	quality.anchor_right = 0.98
	quality.anchor_bottom = 0.17
	quality.pressed.connect(_cycle_quality)
	root.add_child(quality)

	radio_panel = PanelContainer.new()
	radio_panel.anchor_left = 0.24
	radio_panel.anchor_right = 0.76
	radio_panel.anchor_top = 0.72
	radio_panel.anchor_bottom = 0.85
	radio_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.90, 0.65, 0.31)))
	root.add_child(radio_panel)
	var radio_box := VBoxContainer.new()
	radio_box.add_theme_constant_override("separation", 2)
	radio_panel.add_child(radio_box)
	radio_speaker = Label.new()
	radio_speaker.add_theme_font_size_override("font_size", 12)
	radio_speaker.add_theme_color_override("font_color", Color(0.96, 0.72, 0.38))
	radio_box.add_child(radio_speaker)
	radio_caption = Label.new()
	radio_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_caption.add_theme_font_size_override("font_size", 14)
	radio_caption.add_theme_color_override("font_color", Color(0.90, 0.93, 0.98))
	radio_box.add_child(radio_caption)
	radio_panel.visible = false

	ending_panel = PanelContainer.new()
	ending_panel.anchor_left = 0.5
	ending_panel.anchor_right = 0.5
	ending_panel.anchor_top = 0.5
	ending_panel.anchor_bottom = 0.5
	ending_panel.offset_left = -250
	ending_panel.offset_right = 250
	ending_panel.offset_top = -130
	ending_panel.offset_bottom = 130
	ending_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.92, 0.66, 0.30)))
	root.add_child(ending_panel)
	var end_box := VBoxContainer.new()
	end_box.add_theme_constant_override("separation", 10)
	ending_panel.add_child(end_box)
	var end_title := Label.new()
	end_title.text = "FIRST LIGHT  /  COMPLETE"
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title.add_theme_font_size_override("font_size", 28)
	end_title.add_theme_color_override("font_color", Color(0.96, 0.74, 0.42))
	end_box.add_child(end_title)
	ending_copy = Label.new()
	ending_copy.text = "The city has a voice again. Four roads remain."
	ending_copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ending_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ending_copy.add_theme_font_size_override("font_size", 16)
	end_box.add_child(ending_copy)
	var replay := Button.new()
	replay.text = "DRIVE AGAIN"
	replay.custom_minimum_size = Vector2(0, 48)
	replay.pressed.connect(func(): get_tree().reload_current_scene())
	end_box.add_child(replay)
	ending_panel.visible = false

	_touch(root, "◀", Vector2(28, -112), Vector2(88, 78), "left")
	_touch(root, "▶", Vector2(124, -112), Vector2(88, 78), "right")
	_touch(root, "BRAKE", Vector2(-250, -112), Vector2(108, 78), "brake")
	_touch(root, "DRIVE", Vector2(-132, -112), Vector2(120, 78), "drive")
	_set_controls(false)

func _panel_style(accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.018, 0.032, 0.055, 0.93)
	style.border_color = accent
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	return style

func _touch(root: Control, caption: String, offset: Vector2, size: Vector2, action: String) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = size
	button.anchor_left = 0.0 if action in ["left", "right"] else 1.0
	button.anchor_right = button.anchor_left
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = offset.x
	button.offset_right = offset.x + size.x
	button.offset_top = offset.y
	button.offset_bottom = offset.y + size.y
	button.button_down.connect(func(): held[action] = true)
	button.button_up.connect(func(): held[action] = false)
	button.set_meta("drive_control", true)
	root.add_child(button)
	controls.append(button)

func _set_controls(showing: bool) -> void:
	for button in controls:
		button.visible = showing
		button.disabled = not showing
	hud_panel.visible = showing

func _start() -> void:
	started = true
	title_panel.visible = false
	_set_controls(true)
	mission.text = "FIRST LIGHT  /  SIGNAL RELAY 1 OF 3"
	_play_dialogue("dispatcher_intro", "MARA  /  CONTROL", "Three relays. One storm. Keep the last line alive.")

func _play_dialogue(file_name: String, speaker: String, caption: String) -> void:
	radio_speaker.text = speaker
	radio_caption.text = caption
	radio_panel.visible = true
	var audio_path := AUDIO_ROOT + file_name + ".wav"
	if ResourceLoader.exists(audio_path):
		voice_player.stop()
		voice_player.stream = load(audio_path)
		voice_player.play()
	else:
		radio_panel.visible = true

func _on_voice_finished() -> void:
	radio_panel.visible = false

func _cycle_quality() -> void:
	preset = (preset + 1) % PRESETS.size()
	_set_preset(preset)

func _set_preset(level: int) -> void:
	preset_label.text = "GRAPHICS: " + PRESETS[level] + "  /  30 FPS CAP"
	world_environment.glow_enabled = level >= 3
	world_environment.fog_enabled = level >= 2
	if sun:
		sun.shadow_enabled = level >= 3
		sun.directional_shadow_max_distance = 42.0 if level == 3 else 58.0
	get_viewport().scaling_3d_scale = SCALES[level]

func _check_progress() -> void:
	if gate_index < gates.size():
		if car.global_position.distance_to(gates[gate_index].global_position) < 5.7:
			gates[gate_index].queue_free()
			var cleared := gate_index
			gate_index += 1
			match cleared:
				0:
					mission.text = "FIRST LIGHT  /  SIGNAL RELAY 2 OF 3"
					_play_dialogue("tech_echo", "IVO  /  FIELD RECORDING", "The shelter line is still alive. Don't let the storm take it.")
				1:
					mission.text = "FIRST LIGHT  /  SIGNAL RELAY 3 OF 3"
					_play_dialogue("dispatcher_mid", "MARA  /  CONTROL", "I'm hearing a voice from Breakwater House. That line should be dead.")
				2:
					mission.text = "SIGNALS RESTORED  /  REACH THE SOUTH EXIT"
					_play_dialogue("dispatcher_reveal", "MARA  /  CONTROL", "That's my father's lighthouse beacon. He left it running for a reason.")
	elif car.global_position.z < -142.0 and absf(car.global_position.x) < 8.0:
		_finish_run()

func _finish_run() -> void:
	finished = true
	mission.text = "FIRST LIGHT  /  RUN COMPLETE"
	_set_controls(false)
	ending_copy.text = "Greyhaven answers back, one street at a time. Four runs remain before sunrise."
	ending_panel.visible = true
	_play_dialogue("dispatcher_final", "MARA  /  CONTROL", "You brought the city back. Now we can reach the people still waiting beyond the coast.")

func _damage_changed(amount: float) -> void:
	condition.text = "BODY CONDITION  %02d%%" % int(100.0 - amount)

func _static_box(size: Vector3, pos: Vector3, color: Color, solid: bool, casts_shadow: bool = false) -> void:
	var mesh := MeshInstance3D.new()
	var shape_mesh := BoxMesh.new()
	shape_mesh.size = size
	mesh.mesh = shape_mesh
	mesh.position = pos
	mesh.material_override = _mat(color)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.add_child(mesh)
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		collision.shape = box
		collision.position = pos
		body.add_child(collision)
		add_child(body)
	else:
		add_child(mesh)

func _tree(x: float, z: float) -> void:
	_static_box(Vector3(0.32, 2.4, 0.32), Vector3(x, 1.2, z), Color(0.17, 0.11, 0.08), false)
	for n in range(3):
		var crown := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.2 - n * 0.12
		sphere.height = 2.2 - n * 0.16
		crown.mesh = sphere
		crown.position = Vector3(x, 3.1 + n * 0.48, z)
		crown.material_override = _mat(Color(0.07, 0.22, 0.19))
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crown)

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	return material

func _emission(color: Color, energy: float) -> StandardMaterial3D:
	var material := _mat(color)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material

extends Node3D

const Sim = preload("res://world/simulation.gd")
const SAVE_PATH = "user://civilization.json"
const PAPER = Color("#e8e4d3")
const GOLD = Color("#e9c388")
const MUTED = Color("#9caeaa")
var sim = Sim.new()
var terrain: Node3D
var buildings: Node3D
var residents: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var models: Array[Node3D] = []
var materials: Dictionary = {}
var selection: MeshInstance3D
var focus_point := Vector3.ZERO
var yaw: float = 0.76
var zoom: float = 44.0
var selected: int = -1
var speed: int = 1
var accumulator: float = 0.0
var god_mode: bool = false
var smoke: bool = false
var marker: String = ""
var ui: Control
var stats: Label
var clock: Label
var detail: Label
var activity: Label
var speed_buttons: Dictionary = {}
var god_buttons: HBoxContainer
var notice: Label
var status_text: String = ""
var status_time: float = 0.0
var shown_houses: int = 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
    var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
    smoke = args.has("--astralis-smoke")
    for i in range(args.size()-1):
        if args[i] == "--astralis-smoke-marker":
            marker = args[i+1]
    sim.reset()
    if not smoke and FileAccess.file_exists(SAVE_PATH):
        if read_save(SAVE_PATH):
            status_text = "Сохранённый мир загружен"
        else:
            status_text = "Сохранение не прочитано: создан новый мир"
        status_time = 5.0
    make_world()
    make_ui()
    refresh_ui()
    if smoke:
        call_deferred("self_test")

func material(hex: String) -> StandardMaterial3D:
    if materials.has(hex):
        return materials[hex]
    var m := StandardMaterial3D.new()
    m.albedo_color = Color(hex)
    m.roughness = 0.94
    materials[hex] = m
    return m

func mesh(parent: Node3D, shape: Mesh, position: Vector3, hex: String) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.mesh = shape
    node.material_override = material(hex)
    node.position = position
    parent.add_child(node)
    return node

func cube(parent: Node3D, pos: Vector3, extent: Vector3, hex: String) -> MeshInstance3D:
    var shape := BoxMesh.new()
    shape.size = extent
    return mesh(parent,shape,pos,hex)

func cylinder(parent: Node3D, pos: Vector3, top: float, bottom: float, height: float, hex: String, segments: int = 7) -> MeshInstance3D:
    var shape := CylinderMesh.new()
    shape.top_radius = top
    shape.bottom_radius = bottom
    shape.height = height
    shape.radial_segments = segments
    return mesh(parent,shape,pos,hex)

func roof(parent: Node3D, pos: Vector3, width: float, depth: float, height: float, hex: String) -> void:
    var a := Vector3(-width/2,0,-depth/2)
    var b := Vector3(width/2,0,-depth/2)
    var c := Vector3(width/2,0,depth/2)
    var d := Vector3(-width/2,0,depth/2)
    var e := Vector3(0,height,-depth/2)
    var f := Vector3(0,height,depth/2)
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for v in [a,e,f,a,f,d,b,c,f,b,f,e,a,b,e,d,f,c]:
        surface.add_vertex(v)
    surface.generate_normals()
    var node := mesh(parent,surface.commit(),pos,hex)
    var m := material(hex).duplicate() as StandardMaterial3D
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    node.material_override = m

func house(at: Vector2, index: int) -> void:
    var n := Node3D.new()
    buildings.add_child(n)
    n.position = Vector3(at.x,0,at.y)
    var wall_colors := ["#d0b38b","#bba381","#e0c49c"]
    cube(n,Vector3(0,0.12,0),Vector3(3.2,0.24,2.8),"#747366")
    cube(n,Vector3(0,1.08,0),Vector3(2.9,1.9,2.55),wall_colors[index%3])
    roof(n,Vector3(0,2.04,0),3.35,3.05,1.05,["#96543d","#8c6550","#a96f43"][index%3])
    for x in [-1.4,1.4]:
        cube(n,Vector3(x,1.1,1.29),Vector3(0.13,1.86,0.09),"#624d3a")
    cube(n,Vector3(0,1.97,1.29),Vector3(2.9,0.12,0.09),"#624d3a")
    cube(n,Vector3(0,0.58,1.30),Vector3(0.62,1.12,0.08),"#4c4031")
    for x in [-0.95,0.95]:
        cube(n,Vector3(x,1.29,1.30),Vector3(0.47,0.48,0.09),"#f3c97f")
    cube(n,Vector3(0.82,2.8,-0.36),Vector3(0.37,1.3,0.37),"#827b6b")
    cube(n,Vector3(0.82,3.44,-0.36),Vector3(0.50,0.12,0.50),"#695f53")

func tree(x: float,z: float,height: float) -> void:
    cylinder(terrain,Vector3(x,height*0.22,z),0.11,0.20,height*0.44,"#70543b")
    for j in range(3):
        cylinder(terrain,Vector3(x,height*(0.43+j*0.17),z),0.05,height*(0.32-j*0.065),height*0.55,["#406b50","#527b52","#66865a"][j],7)

func make_world() -> void:
    rng.seed = 7221
    env = Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#b4c6c1")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#d4e4dd")
    env.ambient_light_energy = 0.68
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)
    sun = DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48,-35,0)
    sun.light_color = Color("#fff0cf")
    sun.light_energy = 1.1
    sun.shadow_enabled = true
    add_child(sun)
    terrain = Node3D.new()
    buildings = Node3D.new()
    residents = Node3D.new()
    add_child(terrain)
    add_child(buildings)
    add_child(residents)
    cube(terrain,Vector3(0,-0.75,0),Vector3(52,1.4,46),"#6d7852")
    for x in range(-24,25,4):
        for z in range(-20,21,4):
            cube(terrain,Vector3(x,-0.055,z),Vector3(4,0.10,4),["#859861","#91a16b","#89996c","#7e945e"][rng.randi_range(0,3)])
    cube(terrain,Vector3(0,0.015,0),Vector3(2.4,0.035,41),"#b9a17c")
    for z in [-9.0,0.0,9.0]:
        cube(terrain,Vector3(0,0.018,z),Vector3(39,0.038,1.8),"#b9a17c")
    for x in range(5):
        for z in range(5):
            cube(terrain,Vector3(-19+x*1.35,0.045,8+z*1.2),Vector3(1.0,0.12,0.95),"#9c7850")
            for k in range(3):
                cylinder(terrain,Vector3(-19+x*1.35-0.32+k*0.32,0.30,8+z*1.2),0.07,0.04,0.48,"#d4b768",5)
    for i in range(42):
        var x: float = rng.randf_range(-24,-14) if i < 25 else rng.randf_range(14,24)
        var z: float = rng.randf_range(-20,-8) if i < 25 else rng.randf_range(7,20)
        tree(x,z,rng.randf_range(2.0,4.7))
    for i in range(22):
        var rock := SphereMesh.new()
        rock.radius = rng.randf_range(0.3,0.85)
        rock.height = rock.radius*1.3
        rock.radial_segments = 6
        rock.rings = 3
        mesh(terrain,rock,Vector3(rng.randf_range(14,22),0.25,rng.randf_range(-16,-7)),"#92958c")
    for i in range(10):
        var log_mesh := cylinder(terrain,Vector3(-15+float(i%5)*0.43,0.23,-7+float(i/5)*0.46),0.18,0.18,1.8,"#a07e57")
        log_mesh.rotation_degrees.z = 90
    cylinder(terrain,Vector3(0,0.28,0),0.92,1.0,0.55,"#aaa79a",10)
    cylinder(terrain,Vector3(0,0.57,0),0.67,0.67,0.035,"#5f8892",10)
    cube(terrain,Vector3(23,0.02,0),Vector3(4.0,0.06,45.0),"#678e9b")
    cube(terrain,Vector3(23,0.13,0),Vector3(5.2,0.28,2.1),"#9c8058")
    sync_models()
    var ring := TorusMesh.new()
    ring.inner_radius = 0.32
    ring.outer_radius = 0.47
    selection = mesh(self,ring,Vector3.ZERO,"#ffe2a1")
    selection.visible = false
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.current = true
    camera.far = 250.0
    add_child(camera)
    update_camera()

func sync_models() -> void:
    while shown_houses < sim.houses:
        house(Sim.PLOTS[shown_houses],shown_houses)
        shown_houses += 1
    while models.size() < sim.people.size():
        var i: int = models.size()
        var p: Dictionary = sim.people[i]
        var n := Node3D.new()
        residents.add_child(n)
        var pos: Vector2 = p.pos
        n.position = Vector3(pos.x,0,pos.y)
        var color: String = ["#c59b52","#537e62","#788caa","#a36b54"][int(p.job)]
        cylinder(n,Vector3(0,0.45,0),0.16,0.24,0.65,color,8)
        var head := SphereMesh.new()
        head.radius = 0.17
        head.height = 0.34
        head.radial_segments = 8
        head.rings = 4
        mesh(n,head,Vector3(0,0.94,0),"#e2b58b")
        for x in [-0.10,0.10]:
            cube(n,Vector3(x,0.09,0),Vector3(0.12,0.18,0.17),"#514a3e")
        models.append(n)

func update_camera() -> void:
    camera.size = zoom
    camera.position = focus_point + Vector3(sin(yaw)*46,48,cos(yaw)*46)
    camera.look_at(focus_point,Vector3.UP)

func style(bg: Color, border: Color, radius: int = 12) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = bg
    s.border_color = border
    s.set_border_width_all(1)
    s.set_corner_radius_all(radius)
    s.content_margin_left = 12
    s.content_margin_right = 12
    s.content_margin_top = 8
    s.content_margin_bottom = 8
    return s

func panel(rect: Rect2) -> PanelContainer:
    var p := PanelContainer.new()
    ui.add_child(p)
    p.position = rect.position
    p.size = rect.size
    p.add_theme_stylebox_override("panel",style(Color("#172727ef"),Color("#50655d")))
    p.mouse_filter = Control.MOUSE_FILTER_STOP
    return p

func label(text: String, font_size: int = 18, color: Color = PAPER) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size",font_size)
    l.add_theme_color_override("font_color",color)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return l

func button(text: String, fn: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(62,38)
    b.add_theme_font_size_override("font_size",16)
    b.add_theme_color_override("font_color",PAPER)
    b.add_theme_stylebox_override("normal",style(Color("#283b37"),Color("#546c60"),8))
    b.add_theme_stylebox_override("hover",style(Color("#40574a"),GOLD,8))
    b.add_theme_stylebox_override("pressed",style(Color("#726044"),GOLD,8))
    b.pressed.connect(fn)
    return b

func make_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    ui = Control.new()
    layer.add_child(ui)
    ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var top := panel(Rect2(18,16,1564,76))
    var row := HBoxContainer.new()
    top.add_child(row)
    row.add_theme_constant_override("separation",24)
    var title := label("ASTRALIS  /  ЦИВИЛИЗАЦИЯ",22,GOLD)
    row.add_child(title)
    stats = label("",19)
    stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    row.add_child(stats)
    clock = label("",19,GOLD)
    row.add_child(clock)
    row.add_child(button("Сохранить",func(): save_world()))
    row.add_child(button("Выход",func():
        save_world()
        get_tree().quit()))
    var right := panel(Rect2(1240,110,342,350))
    var inspect := VBoxContainer.new()
    right.add_child(inspect)
    inspect.add_theme_constant_override("separation",12)
    inspect.add_child(label("НАСЕЛЕНИЕ",15,GOLD))
    detail = label("Выбери жителя на карте",19)
    detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    detail.custom_minimum_size = Vector2(306,172)
    inspect.add_child(detail)
    inspect.add_child(button("Следующий житель",func():
        selected = (selected+1)%sim.people.size()
        refresh_ui()))
    inspect.add_child(button("К жителю",func():
        if selected >= 0:
            focus_point = models[selected].position
            update_camera()))
    var journal := panel(Rect2(18,610,530,220))
    var journal_col := VBoxContainer.new()
    journal.add_child(journal_col)
    journal_col.add_child(label("ЛЕТОПИСЬ  /  СОБЫТИЯ",15,GOLD))
    activity = label("",15)
    activity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    activity.custom_minimum_size = Vector2(500,155)
    journal_col.add_child(activity)
    var controls := panel(Rect2(562,758,660,126))
    var col := VBoxContainer.new()
    controls.add_child(col)
    var time := HBoxContainer.new()
    time.add_theme_constant_override("separation",8)
    col.add_child(time)
    time.add_child(label("ВРЕМЯ",15,GOLD))
    for value in [0,1,5,10,100]:
        var v: int = value
        var b := button("Ⅱ" if v == 0 else "×"+str(v),func(): set_speed(v))
        speed_buttons[v] = b
        time.add_child(b)
    time.add_child(button("Бог",func():
        god_mode = not god_mode
        god_buttons.visible = god_mode
        refresh_ui()))
    god_buttons = HBoxContainer.new()
    col.add_child(god_buttons)
    god_buttons.add_child(button("+ Ресурсы",func():
        sim.grant()
        refresh_ui()))
    god_buttons.add_child(button("+ Дом",func():
        if sim.build_house(true):
            sync_models()
            refresh_ui()))
    god_buttons.visible = false
    col.add_child(label("WASD — камера   •   ПКМ — поворот   •   Колесо — масштаб",13,MUTED))
    notice = label("",17,GOLD)
    ui.add_child(notice)
    notice.position = Vector2(570,710)
    notice.size = Vector2(650,40)
    notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func set_speed(v: int) -> void:
    speed = v
    accumulator = 0.0
    refresh_ui()

func refresh_ui() -> void:
    stats.text = "Жители %d / %d    |    Еда %d    Дерево %d    Камень %d    Дома %d" % [sim.people.size(),sim.houses*4,sim.food,sim.wood,sim.stone,sim.houses]
    clock.text = "День %d  ·  %02d:%02d" % [sim.day,int(sim.minute/60),sim.minute%60]
    var lines: Array[String] = []
    for i in range(mini(5,sim.logs.size())):
        lines.append(sim.logs[i])
    activity.text = "\n\n".join(lines)
    for v in speed_buttons:
        var b: Button = speed_buttons[v]
        b.modulate = GOLD if int(v)==speed else Color.WHITE
    if selected >= 0 and selected < sim.people.size():
        var p: Dictionary = sim.people[selected]
        detail.text = "%s · %d лет\n%s\n\nДействие: %s\nГолод: %d %%\nЭнергия: %d %%\nДом №%d" % [p.name,p.age,Sim.JOBS[int(p.job)],p.task,p.hunger,p.energy,int(p.home)+1]
    else:
        detail.text = "Выбери жителя на карте\n\nЖители самостоятельно работают, питаются, отдыхают и строят дома.\n\nРежим: "+("Бог" if god_mode else "Наблюдатель")
    notice.text = status_text if status_time > 0.0 else ""
    var light: float = clampf(sin(float(sim.minute-360)/1440.0*TAU),0.0,1.0)
    sun.light_energy = lerpf(0.16,1.15,light)
    sun.rotation_degrees = Vector3(-18.0-light*52.0,float(sim.minute)/4.0-95.0,0)
    sun.light_color = Color("#a3b8e3").lerp(Color("#fff0cf"),light)
    env.ambient_light_energy = lerpf(0.36,0.78,light)
    env.background_color = Color("#314559").lerp(Color("#b4c6c1"),light)

func _process(delta: float) -> void:
    if not is_instance_valid(camera) or smoke:
        return
    var direction := Vector3.ZERO
    if Input.is_physical_key_pressed(KEY_W): direction.z -= 1
    if Input.is_physical_key_pressed(KEY_S): direction.z += 1
    if Input.is_physical_key_pressed(KEY_A): direction.x -= 1
    if Input.is_physical_key_pressed(KEY_D): direction.x += 1
    if direction.length_squared() > 0:
        focus_point += direction.normalized().rotated(Vector3.UP,yaw)*delta*zoom*0.5
        focus_point.x = clampf(focus_point.x,-25,25)
        focus_point.z = clampf(focus_point.z,-22,22)
        update_camera()
    if speed > 0:
        accumulator += delta*speed
        var count: int = 0
        while accumulator >= 0.5 and count < 30:
            accumulator -= 0.5
            sim.tick()
            count += 1
        if count > 0:
            sync_models()
            refresh_ui()
    for i in range(models.size()):
        var p: Vector2 = sim.people[i].pos
        var target := Vector3(p.x,0,p.y)
        models[i].position = models[i].position.lerp(target,minf(1.0,delta*maxf(5.0,float(speed)*3.0)))
    selection.visible = selected >= 0 and selected < models.size()
    if selection.visible:
        selection.position = models[selected].position + Vector3(0,0.05,0)
    if status_time > 0:
        status_time -= delta
        if status_time <= 0:
            notice.text = ""

func _unhandled_input(event: InputEvent) -> void:
    if not is_instance_valid(camera):
        return
    if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        yaw -= event.relative.x*0.008
        update_camera()
    if event is InputEventMouseButton and event.pressed:
        match event.button_index:
            MOUSE_BUTTON_WHEEL_UP:
                zoom = maxf(16,zoom-3)
                update_camera()
            MOUSE_BUTTON_WHEEL_DOWN:
                zoom = minf(76,zoom+3)
                update_camera()
            MOUSE_BUTTON_LEFT:
                var best: float = 27.0
                var index: int = -1
                for i in range(models.size()):
                    var at: Vector3 = models[i].position + Vector3(0,0.65,0)
                    if camera.is_position_behind(at):
                        continue
                    var distance: float = camera.unproject_position(at).distance_to(event.position)
                    if distance < best:
                        best = distance
                        index = i
                selected = index
                refresh_ui()
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
        set_speed(0 if speed > 0 else 1)

func write_save(path: String) -> bool:
    var f := FileAccess.open(path,FileAccess.WRITE)
    if f == null:
        return false
    f.store_string(JSON.stringify(sim.snapshot()))
    f.close()
    return true

func read_save(path: String) -> bool:
    if not FileAccess.file_exists(path):
        return false
    var data = JSON.parse_string(FileAccess.get_file_as_string(path))
    return data is Dictionary and sim.restore(data)

func save_world() -> void:
    if smoke:
        return
    var temp: String = SAVE_PATH+".tmp"
    var ok: bool = write_save(temp)
    if ok:
        ok = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(SAVE_PATH)) == OK
    status_text = "Мир сохранён" if ok else "Не удалось сохранить мир"
    status_time = 3.0
    refresh_ui()

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(ui) and not smoke:
        save_world()

func self_test() -> void:
    var good: bool = sim.people.size()==30 and models.size()==30 and shown_houses==8
    var start_ticks: int = sim.ticks
    var first_pos: Vector2 = sim.people[0].pos
    for i in range(180):
        sim.tick()
    good = good and sim.ticks==start_ticks+180 and sim.people[0].pos!=first_pos
    good = good and sim.houses>=8 and sim.food>=0
    sim.grant()
    good = good and sim.build_house(true)
    sync_models()
    selected = 0
    refresh_ui()
    var path: String = "user://smoke-"+str(OS.get_process_id())+".json"
    var saved_food: int = sim.food
    good = good and write_save(path)
    sim.food = 0
    good = good and read_save(path) and sim.food==saved_food
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    if good and not marker.is_empty():
        var f := FileAccess.open(marker,FileAccess.WRITE)
        if f != null:
            f.store_string("ASTRALIS_GODOT_READY")
            f.close()
        else:
            good = false
    if not good:
        push_error("ASTRALIS_SMOKE_FAILED")
    get_tree().quit(0 if good else 1)

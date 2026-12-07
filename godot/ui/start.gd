extends Control

const Store = preload("res://data/profile.gd")
const ATMOSPHERE = preload("res://ui/atmosphere.gdshader")
const INK = Color("#e8eeed")
const MUTED = Color("#91a4ab")
const ACCENT = Color("#c4e3b6")
const DARK = Color("#0c171e")
const LINE = Color("#344c53")
const RED = Color("#f5a69c")

var store: Store
var profile: Dictionary = {}
var language: String = "ru"
var page: String = ""
var screen: Control
var message: Label
var name_box: LineEdit
var controls: Dictionary = {}
var smoke: bool = false
var smoke_path: String = ""
var smoke_dir: String = ""
var settings := ConfigFile.new()

func _ready() -> void:
    var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
    for i in args.size():
        if args[i] in ["-astralis-lang", "--astralis-lang"] and i + 1 < args.size() and args[i+1] in ["ru","en"]:
            language = args[i+1]
        if args[i] in ["-astralis-smoke", "--astralis-smoke"]:
            smoke = true
        if args[i] == "--astralis-smoke-marker" and i + 1 < args.size():
            smoke_path = args[i+1]
    if smoke:
        smoke_dir = "user://smoke-" + Crypto.new().generate_random_bytes(8).hex_encode()
        store = Store.new(smoke_dir.path_join("profile.json"))
    else:
        store = Store.new()
        settings.load("user://settings.cfg")
        Engine.max_fps = int(settings.get_value("display", "fps", 60))
        if bool(settings.get_value("display", "fullscreen", false)):
            DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
    profile = store.load_profile(not smoke)
    if not profile.is_empty():
        language = profile.language
    await boot()
    if smoke:
        await self_test()

func tr2(ru: String, en: String) -> String:
    return en if language == "en" else ru

func place(node: Control, rect: Rect2, parent: Control = null) -> Control:
    var target := screen if parent == null else parent
    target.add_child(node)
    node.position = rect.position
    node.size = rect.size
    return node

func begin(next: String) -> void:
    if is_instance_valid(screen):
        remove_child(screen)
        screen.queue_free()
    screen = Control.new()
    screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(screen)
    screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    page = next
    controls.clear()
    message = null
    name_box = null

func block(rect: Rect2, color: Color) -> ColorRect:
    var b := ColorRect.new()
    b.color = color
    b.mouse_filter = Control.MOUSE_FILTER_IGNORE
    place(b, rect)
    return b

func text_label(value: String, rect: Rect2, font_size: int = 22, color: Color = INK, alignment: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
    var l := Label.new()
    l.text = value
    l.horizontal_alignment = alignment
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.add_theme_font_size_override("font_size", font_size)
    l.add_theme_color_override("font_color", color)
    l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    place(l, rect)
    return l

func style(bg: Color, border: Color, width: int = 1) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = bg
    s.border_color = border
    s.set_border_width_all(width)
    s.set_corner_radius_all(3)
    s.content_margin_left = 18
    s.content_margin_right = 18
    return s

func action(key: String, title: String, rect: Rect2, handler: Callable, primary: bool = false) -> Button:
    var b := Button.new()
    b.text = title
    b.add_theme_font_size_override("font_size", 21)
    b.add_theme_color_override("font_color", DARK if primary else INK)
    b.add_theme_color_override("font_hover_color", DARK if primary else INK)
    b.add_theme_color_override("font_pressed_color", DARK if primary else INK)
    b.add_theme_color_override("font_focus_color", DARK if primary else INK)
    b.add_theme_stylebox_override("normal", style(ACCENT if primary else Color("#14252d"), ACCENT if primary else LINE))
    b.add_theme_stylebox_override("hover", style(Color("#e1f3d9") if primary else Color("#263e47"), ACCENT))
    b.add_theme_stylebox_override("pressed", style(Color("#a5c89c") if primary else Color("#1b303a"), ACCENT))
    var focus := style(Color(0,0,0,0), Color("#e0f6d5"), 2)
    b.add_theme_stylebox_override("focus", focus)
    b.pressed.connect(handler)
    place(b, rect)
    controls[key] = b
    return b

func emblem(center: Vector2, factor: float = 1.0, color: Color = ACCENT) -> void:
    var l := Line2D.new()
    var points := PackedVector2Array([Vector2(0,-29),Vector2(24,0),Vector2(0,29),Vector2(-24,0),Vector2(0,-29)])
    l.points = points
    l.position = center
    l.scale = Vector2.ONE * factor
    l.default_color = color
    l.width = 1.5
    l.antialiased = true
    screen.add_child(l)
    var inner := Line2D.new()
    inner.points = PackedVector2Array([Vector2(0,-14),Vector2(8,0),Vector2(0,14),Vector2(-8,0),Vector2(0,-14)])
    inner.position = center
    inner.scale = Vector2.ONE * factor
    inner.default_color = color
    inner.width = 1.4
    inner.antialiased = true
    screen.add_child(inner)

func backdrop() -> void:
    var bg := block(Rect2(0,0,1600,900), Color.WHITE)
    var material := ShaderMaterial.new()
    material.shader = ATMOSPHERE
    bg.material = material
    block(Rect2(48,96,1504,1), LINE)
    block(Rect2(48,810,1504,1), LINE)
    block(Rect2(48,96,116,2), ACCENT)
    text_label("A S T R A L I S", Rect2(48,25,400,58), 29, INK, HORIZONTAL_ALIGNMENT_LEFT)
    text_label(tr2("ПЕРВОЕ ПРОБУЖДЕНИЕ", "F I R S T   A W A K E N I N G"), Rect2(1000,25,552,58), 16, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
    text_label("0.1.0  /  GODOT", Rect2(48,830,500,40), 15, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
    text_label(tr2("ЛОКАЛЬНЫЙ ПРОФИЛЬ  /  WINDOWS", "LOCAL PROFILE  /  WINDOWS"), Rect2(900,830,652,40), 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func fade_in() -> void:
    if smoke:
        return
    screen.modulate.a = 0.0
    var tween := create_tween()
    tween.tween_property(screen, "modulate:a", 1.0, 0.28)

func boot() -> void:
    begin("boot")
    block(Rect2(0,0,1600,900), Color.BLACK)
    emblem(Vector2(800,315), 1.1, Color.WHITE)
    text_label("A S T R A L I S", Rect2(180,375,1240,94), 66, Color.WHITE)
    text_label("B E Y O N D   T H E   H O R I Z O N", Rect2(200,475,1200,45), 19, Color.WHITE)
    screen.modulate.a = 0.0
    var tween := create_tween()
    tween.tween_property(screen, "modulate:a", 1.0, 0.65 if smoke else 0.8).set_trans(Tween.TRANS_SINE)
    tween.tween_interval(0.1 if smoke else 1.4)
    tween.tween_property(screen, "modulate:a", 0.0, 0.35 if smoke else 0.65).set_trans(Tween.TRANS_SINE)
    await tween.finished
    entry()

func entry() -> void:
    begin("entry")
    backdrop()
    emblem(Vector2(800,200), 1.25)
    text_label("A S T R A L I S", Rect2(200,245,1200,96), 63)
    text_label(tr2("ПРОБУЖДЕНИЕ НАЧИНАЕТСЯ","THE AWAKENING BEGINS"), Rect2(300,342,1000,44), 20, MUTED)
    block(Rect2(740,404,120,2), ACCENT)
    if profile.is_empty():
        action("create", tr2("Создать профиль","Create profile"), Rect2(580,510,440,64), edit_profile, true)
        text_label(tr2("Локальная учётная запись · без пароля","Local account · no password"), Rect2(450,590,700,40), 17, MUTED)
    else:
        text_label(profile.name, Rect2(380,435,840,56), 30)
        text_label("UID   " + profile.uid, Rect2(480,490,640,35), 17, MUTED)
        action("continue", tr2("Продолжить","Continue"), Rect2(580,547,440,62), main_menu, true)
        action("edit", tr2("Изменить профиль","Edit profile"), Rect2(580,625,440,50), edit_profile)
    action("lang", "RU" if language == "en" else "EN", Rect2(1310,731,82,48), func(): change_language(entry))
    action("exit", tr2("Выход","Exit"), Rect2(1404,731,148,48), func(): get_tree().quit())
    fade_in()

func edit_profile() -> void:
    begin("profile")
    backdrop()
    block(Rect2(490,184,620,530), Color("#101e26"))
    block(Rect2(490,184,620,2), ACCENT)
    text_label(tr2("ПРОФИЛЬ ИГРОКА","PLAYER PROFILE"), Rect2(520,228,560,56), 32)
    text_label(tr2("Имя путешественника","Traveler name"), Rect2(570,310,460,35), 20, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
    name_box = LineEdit.new()
    name_box.max_length = 24
    name_box.text = profile.get("name", "")
    name_box.placeholder_text = tr2("Введите имя","Enter a name")
    name_box.add_theme_font_size_override("font_size", 25)
    name_box.add_theme_color_override("font_color", INK)
    name_box.add_theme_stylebox_override("normal", style(Color("#09141b"), LINE))
    name_box.add_theme_stylebox_override("focus", style(Color("#09141b"), ACCENT, 2))
    name_box.text_submitted.connect(func(_value: String): save_profile())
    place(name_box, Rect2(570,358,460,60))
    message = text_label(tr2("2–24 символа · сохранение на этом ПК","2–24 characters · saved on this PC"), Rect2(510,431,580,36), 17, MUTED)
    action("save", tr2("Сохранить","Save"), Rect2(570,488,460,60), save_profile, true)
    action("back", tr2("Назад","Back"), Rect2(570,566,460,50), entry)
    text_label(tr2("Серверная авторизация пока не подключена.","Online sign-in is not connected yet."), Rect2(508,647,584,36), 16, MUTED)
    name_box.grab_focus()
    fade_in()

func save_profile() -> void:
    if not Store.valid_name(name_box.text.strip_edges()):
        message.text = tr2("Введите корректное имя из 2–24 символов.","Enter a valid name, 2–24 characters.")
        message.add_theme_color_override("font_color", RED)
        return
    if not store.save_name(name_box.text, language):
        message.text = tr2("Не удалось сохранить профиль.","Could not save your profile.")
        message.add_theme_color_override("font_color", RED)
        return
    profile = store.data.duplicate()
    main_menu()

func main_menu() -> void:
    if profile.is_empty():
        entry()
        return
    begin("menu")
    backdrop()
    text_label(tr2("ДОБРО ПОЖАЛОВАТЬ","WELCOME"), Rect2(300,221,1000,60), 21, ACCENT)
    text_label(profile.name, Rect2(170,289,1260,100), 62)
    text_label("UID   " + profile.uid, Rect2(420,397,760,48), 20, MUTED)
    block(Rect2(530,478,540,1), LINE)
    text_label(tr2("Мир ASTRALIS ещё создаётся","The world of ASTRALIS is still in development"), Rect2(240,498,1120,58), 29)
    text_label(tr2("Профиль и настройки уже доступны.","Profile and settings are available."), Rect2(300,558,1000,46), 19, MUTED)
    action("settings", tr2("Настройки","Settings"), Rect2(510,642,280,58), show_settings)
    action("signout", tr2("К экрану входа","Back to sign-in"), Rect2(810,642,280,58), entry)
    action("exit", tr2("Выход","Exit"), Rect2(1384,731,168,48), func(): get_tree().quit())
    fade_in()

func change_language(next: Callable) -> void:
    var candidate := "en" if language == "ru" else "ru"
    if not profile.is_empty():
        var updated := profile.duplicate()
        updated.language = candidate
        if not store.save(updated):
            push_warning("Unable to save language")
            return
        profile = store.data.duplicate()
    language = candidate
    next.call()

func show_settings() -> void:
    begin("settings")
    backdrop()
    block(Rect2(490,177,620,550), Color("#101e26"))
    block(Rect2(490,177,620,2), ACCENT)
    text_label(tr2("НАСТРОЙКИ","SETTINGS"), Rect2(510,208,580,65), 34)
    text_label(tr2("Язык интерфейса","Interface language"), Rect2(570,300,460,35), 19, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
    action("language", "English  /  Русский" if language == "en" else "Русский  /  English", Rect2(570,340,460,54), func(): change_language(show_settings), true)
    var full := bool(settings.get_value("display","fullscreen",false))
    var fps := int(settings.get_value("display","fps",60))
    action("fullscreen", tr2("Режим: полноэкранный","Mode: fullscreen") if full else tr2("Режим: оконный","Mode: windowed"), Rect2(570,418,460,53), toggle_fullscreen)
    action("fps", tr2("Лимит FPS: ","FPS limit: ") + str(fps), Rect2(570,488,460,53), toggle_fps)
    action("back", tr2("Назад","Back"), Rect2(570,613,460,54), main_menu)
    fade_in()

func toggle_fullscreen() -> void:
    var full := not bool(settings.get_value("display","fullscreen",false))
    settings.set_value("display","fullscreen",full)
    if not smoke:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
        settings.save("user://settings.cfg")
    show_settings()

func toggle_fps() -> void:
    var fps := int(settings.get_value("display","fps",60))
    fps = 120 if fps == 60 else 60
    settings.set_value("display","fps",fps)
    if not smoke:
        Engine.max_fps = fps
        settings.save("user://settings.cfg")
    show_settings()

func fail(reason: String) -> void:
    push_error("ASTRALIS_SMOKE_FAILED: " + reason)
    get_tree().quit(17)

func self_test() -> void:
    if page != "entry" or not controls.has("create"):
        fail("initial entry")
        return
    controls["create"].pressed.emit()
    if page != "profile" or not is_instance_valid(name_box):
        fail("profile navigation")
        return
    name_box.text = "a"
    controls["save"].pressed.emit()
    if page != "profile" or not profile.is_empty():
        fail("invalid name accepted")
        return
    name_box.text = "Путешественник"
    controls["save"].pressed.emit()
    if page != "menu" or profile.get("name") != "Путешественник" or not Store.valid_uid(profile.get("uid","")):
        fail("profile creation")
        return
    var uid: String = profile.uid
    var previous_language := language
    controls["settings"].pressed.emit()
    controls["language"].pressed.emit()
    if language == previous_language or page != "settings":
        fail("language switch")
        return
    controls["fps"].pressed.emit()
    if int(settings.get_value("display","fps",0)) != 120:
        fail("fps setting")
        return
    controls["back"].pressed.emit()
    controls["signout"].pressed.emit()
    controls["edit"].pressed.emit()
    name_box.text = "Traveler"
    controls["save"].pressed.emit()
    var persisted: Dictionary = Store.new(smoke_dir.path_join("profile.json")).load_profile(false)
    if persisted.get("name") != "Traveler" or persisted.get("uid") != uid or persisted.get("language") != language:
        fail("persistent profile roundtrip")
        return
    for filename in ["profile.json","profile.json.bak","profile.json.tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_dir.path_join(filename)))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_dir))
    if not smoke_path.is_empty():
        var marker := FileAccess.open(smoke_path, FileAccess.WRITE)
        if marker == null:
            fail("marker write")
            return
        marker.store_string("ASTRALIS_GODOT_READY")
        marker.close()
    print("ASTRALIS_GODOT_READY")
    get_tree().quit(0)

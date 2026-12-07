extends RefCounted

var location: String
var data: Dictionary = {}
var last_error: String = ""

func _init(path: String = "user://profile.json") -> void:
    location = path

static func valid_name(value: String) -> bool:
    if value.length() < 2 or value.length() > 24 or value != value.strip_edges():
        return false
    for i in value.length():
        var c := value.unicode_at(i)
        if c < 32 or c == 127 or (c >= 128 and c <= 159) or c == 8232 or c == 8233:
            return false
    return true

static func valid_uid(value: String) -> bool:
    if value.length() != 12:
        return false
    for c in value.to_upper():
        if not c in "0123456789ABCDEF":
            return false
    return true

static func validated(raw: Variant) -> Dictionary:
    if not raw is Dictionary:
        return {}
    if not raw.get("name") is String or not raw.get("uid") is String or not raw.get("language") is String:
        return {}
    if not valid_name(raw.name) or not valid_uid(raw.uid) or raw.language not in ["ru", "en"]:
        return {}
    return {"name": raw.name, "uid": raw.uid.to_upper(), "language": raw.language}

func read_file(path: String) -> Dictionary:
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null or f.get_length() > 8192:
        return {}
    return validated(JSON.parse_string(f.get_as_text()))

func load_profile(migrate: bool = true) -> Dictionary:
    last_error = ""
    data = read_file(location)
    if data.is_empty():
        data = read_file(location + ".bak")
    if data.is_empty() and migrate and OS.get_name() == "Windows" and location == "user://profile.json":
        var local := OS.get_environment("LOCALAPPDATA")
        if not local.is_empty():
            var legacy := local.path_join("ASTRALIS/GameProfile/profile.txt")
            var f := FileAccess.open(legacy, FileAccess.READ)
            if f != null and f.get_length() <= 4096:
                var lines := f.get_as_text().replace("\r", "").strip_edges().split("\n")
                if lines.size() == 3:
                    var imported := validated({"uid":lines[0], "name":lines[1], "language":lines[2]})
                    if not imported.is_empty():
                        save(imported)
    return data.duplicate()

func save(raw: Dictionary) -> bool:
    last_error = ""
    var next := validated(raw)
    if next.is_empty():
        last_error = "invalid profile"
        return false
    var absolute := ProjectSettings.globalize_path(location)
    var temp := absolute + ".tmp"
    var backup := absolute + ".bak"
    var dir := absolute.get_base_dir()
    if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
        last_error = "directory"
        return false
    var f := FileAccess.open(temp, FileAccess.WRITE)
    if f == null:
        last_error = "write"
        return false
    f.store_string(JSON.stringify(next))
    f.flush()
    f.close()
    if read_file(temp) != next:
        last_error = "verify"
        return false
    if FileAccess.file_exists(absolute):
        if FileAccess.file_exists(backup):
            if DirAccess.remove_absolute(backup) != OK:
                last_error = "backup"
                return false
        if DirAccess.rename_absolute(absolute, backup) != OK:
            last_error = "backup"
            return false
    if DirAccess.rename_absolute(temp, absolute) != OK:
        if FileAccess.file_exists(backup):
            DirAccess.rename_absolute(backup, absolute)
        last_error = "replace"
        return false
    data = next
    return true

func save_name(name: String, language: String) -> bool:
    var uid: String = data.get("uid", "")
    if uid.is_empty():
        uid = Crypto.new().generate_random_bytes(6).hex_encode().to_upper()
    return save({"name": name.strip_edges(), "uid": uid, "language": language})

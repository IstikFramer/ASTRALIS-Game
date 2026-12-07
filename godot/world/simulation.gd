extends RefCounted

const NAMES = ["Алексей","Мирон","Егор","Иван","Фёдор","Данила","Роман","Лев","Матвей","Арсений","Ярослав","Пётр","Анна","Мария","Дарья","Елена","Вера","София","Алиса","Милана","Лидия","Ольга","Агата","Нина","Василиса","Полина","Таисия","Марта","Ульяна","Ирина"]
const JOBS = ["Фермер","Лесоруб","Каменщик","Строитель"]
const WORK = [Vector2(-13,10),Vector2(-17,-12),Vector2(17,-11),Vector2(1,1)]
const PLOTS = [Vector2(-5,-5),Vector2(5,-5),Vector2(-5,5),Vector2(5,5),Vector2(-10,-5),Vector2(10,-5),Vector2(-10,5),Vector2(10,5),Vector2(-5,13),Vector2(5,13),Vector2(-5,-13),Vector2(5,-13),Vector2(10,13),Vector2(10,-13),Vector2(-10,-13)]
var people: Array[Dictionary] = []
var houses: int = 8
var food: int = 180
var wood: int = 65
var stone: int = 30
var minute: int = 360
var day: int = 1
var ticks: int = 0
var construction: int = 0
var logs: Array[String] = []
var rng := RandomNumberGenerator.new()

func reset() -> void:
    rng.seed = 42017
    houses = 8
    food = 180
    wood = 65
    stone = 30
    minute = 360
    day = 1
    ticks = 0
    construction = 0
    people.clear()
    logs.clear()
    for i in range(30):
        var job: int = 0 if i < 11 else (1 if i < 19 else (2 if i < 25 else 3))
        add_person(i, job)
    event("Основано поселение. 30 жителей начали новую жизнь.")

func add_person(i: int, job: int) -> void:
    var home: int = i % houses
    var pos: Vector2 = PLOTS[home] + Vector2(0,2.4)
    people.append({"name":NAMES[i % NAMES.size()] + (" " + str(i+1) if i >= NAMES.size() else ""), "job":job, "home":home,"hunger":rng.randi_range(0,25),"energy":rng.randi_range(75,100),"pos":pos,"task":"Дома","age":rng.randi_range(19,54)})

func event(message: String) -> void:
    logs.push_front("День %d · %02d:%02d  %s" % [day, int(minute / 60), minute % 60, message])
    if logs.size() > 35:
        logs.pop_back()

func tick() -> void:
    ticks += 1
    minute += 5
    if minute >= 1440:
        minute -= 1440
        day += 1
        event("Наступил новый день.")
        if day % 2 == 0 and people.size() < houses * 4 and people.size() < 60 and food >= 100:
            food -= 15
            add_person(people.size(), people.size() % 4)
            event("В поселение пришёл новый житель.")
    var working: bool = minute >= 360 and minute < 1140
    for i in range(people.size()):
        var p: Dictionary = people[i]
        var job: int = int(p.job)
        var home: Vector2 = PLOTS[int(p.home)] + Vector2(0,2.4)
        var target: Vector2 = home
        var position: Vector2 = p.pos
        if ticks % 3 == 0:
            p.hunger = mini(100, int(p.hunger)+2)
        if int(p.hunger) >= 55:
            target = Vector2(0,0)
            p.task = "Ищет еду"
            if position.distance_to(target) < 3.0 and food > 0:
                food -= 1
                p.hunger = maxi(0,int(p.hunger)-45)
                p.task = "Ест"
        elif not working or int(p.energy) < 20:
            p.task = "Отдыхает"
            if position.distance_to(home) < 1.4:
                p.energy = mini(100,int(p.energy)+4)
        else:
            target = WORK[job] + Vector2(float(i % 4)-1.5,float(i % 3)-1.0)
            p.task = "Идёт на работу"
            if position.distance_to(target) < 1.2:
                p.task = ["Выращивает пищу","Рубит древесину","Добывает камень","Строит"][job]
                if ticks % 3 == i % 3:
                    p.energy = maxi(0,int(p.energy)-1)
                if ticks % 6 == i % 6:
                    match job:
                        0: food += 1
                        1: wood += 1
                        2: stone += 1
                        3: construction += 1
        p.pos = position.move_toward(target,1.35)
        people[i] = p
    if construction >= 65 and houses < PLOTS.size() and wood >= 45 and stone >= 20:
        construction = 0
        build_house(false)
    if ticks % 144 == 0:
        event("Поселение: %d жителей, %d еды, %d дерева." % [people.size(),food,wood])

func build_house(free: bool) -> bool:
    if houses >= PLOTS.size():
        return false
    if not free:
        if wood < 45 or stone < 20:
            return false
        wood -= 45
        stone -= 20
    houses += 1
    event("Построен новый дом. Вместимость: %d." % (houses*4))
    return true

func grant() -> void:
    food += 100
    wood += 100
    stone += 50
    event("Получена помощь наблюдателя.")

func snapshot() -> Dictionary:
    var residents: Array = []
    for p in people:
        var item: Dictionary = p.duplicate(true)
        var v: Vector2 = item.pos
        item.pos = [v.x,v.y]
        residents.append(item)
    return {"schema":1,"day":day,"minute":minute,"ticks":ticks,"houses":houses,"food":food,"wood":wood,"stone":stone,"construction":construction,"people":residents,"logs":logs.duplicate(),"rng":str(rng.state)}

func restore(data: Dictionary) -> bool:
    if int(data.get("schema",0)) != 1 or not data.get("people",[]) is Array:
        return false
    var h: int = int(data.get("houses",0))
    var residents: Array = data.get("people",[])
    if h < 8 or h > PLOTS.size() or residents.size() < 1 or residents.size() > 60:
        return false
    var converted: Array[Dictionary] = []
    for value in residents:
        if not value is Dictionary:
            return false
        var p: Dictionary = value.duplicate(true)
        var xy = p.get("pos",[])
        if not xy is Array or xy.size() != 2 or int(p.get("home",-1)) < 0 or int(p.get("home",-1)) >= h or int(p.get("job",-1)) < 0 or int(p.get("job",-1)) >= JOBS.size():
            return false
        if not p.has("name") or not p.has("task") or not p.has("hunger") or not p.has("energy") or not p.has("age"):
            return false
        p.pos = Vector2(clampf(float(xy[0]),-24,24),clampf(float(xy[1]),-22,22))
        converted.append(p)
    houses = h
    people = converted
    day = maxi(1,int(data.get("day",1)))
    minute = clampi(int(data.get("minute",360)),0,1439)
    ticks = maxi(0,int(data.get("ticks",0)))
    food = maxi(0,int(data.get("food",0)))
    wood = maxi(0,int(data.get("wood",0)))
    stone = maxi(0,int(data.get("stone",0)))
    construction = maxi(0,int(data.get("construction",0)))
    logs.clear()
    var entries = data.get("logs",[])
    if entries is Array:
        for i in range(mini(35,entries.size())):
            logs.append(str(entries[i]))
    rng.seed = 42017
    if str(data.get("rng","")).is_valid_int():
        rng.state = str(data.rng).to_int()
    return true

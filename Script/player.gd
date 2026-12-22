extends CharacterBody2D

## حرکت هشت‌جهته برای RPG بالا-به-پایین (بدون گراویتی)
## انیمیشن‌ها: Ista_*  /  Run_*  /  Attak_*   با پسوندهای  Up , Done(پایین) , R(راست)
## جهت چپ = همان R با flip_h

@export var speed: float = 200.0
## اگه true باشه موقع حرکت قطری انیمیشن کناری (R) پخش میشه،
## اگه false باشه انیمیشن Up/Done پخش میشه
@export var diagonal_uses_side: bool = true

## موقعیت HitBox نسبت به پلیر، برای هر جهت.
## راست همون عددیه که توی ادیتور داشتی. چپ خودکار آینه‌ی راسته (x منفی میشه).
## Up و Down رو با دیدن بازی تنظیم کن.
@export_group("HitBox")
@export var hitbox_right: Vector2 = Vector2(8, -1)
@export var hitbox_up: Vector2 = Vector2(0, -9)
@export var hitbox_down: Vector2 = Vector2(0, 9)

@export_group("Slow (Goo)")
## سرعت کند شدن موقع رفتن توی لزجی. بیشتر = زودتر کند میشه
@export var slow_in_rate: float = 8.0
## سرعت برگشتن به سرعت عادی بعد از خروج. کمتر = خروج نرم‌تر و "ملو"تر
@export var slow_out_rate: float = 1.2
## انیمیشن دویدن هم موقع کندی، کند پخش بشه؟
@export var slow_animation: bool = true

@export_group("Footsteps")
## اسم نود TileMapLayer زمین (همونی که چمن و سنگ‌فرش توشه). خودکار پیداش می‌کنه
@export var ground_layer_name: StringName = &"TileMapLayer_Map"
## شماره‌ی سورس‌های TileSet که صداشون "سنگ" هست. بقیه‌ی زمین‌ها = چمن (Path_Tile = 1)
@export var rock_source_ids: Array[int] = [1]
## بلندی صدا (دسی‌بل). فایل چمن خیلی کم‌صداتر از سنگ ضبط شده، برای همین جبران شده
@export var grass_volume_db: float = 11.0
@export var rock_volume_db: float = -4.0
## چند ثانیه طول بکشه تا صدا نرم وارد یا خارج بشه
@export var footstep_fade_time: float = 0.15
## کمتر از این سرعت واقعی (پیکسل بر ثانیه) یعنی ایستاده (مثلاً چسبیده به دیوار)
@export var footstep_min_speed: float = 15.0
## موقع کند شدن توی لزجی، صدا تا چه حد "کلفت" بشه (۱ = بدون تغییر، کمتر = کلفت‌تر)
@export_range(0.1, 1.0) var slow_min_pitch: float = 0.6
## موقع کند شدن توی لزجی، صدا تا چه حد آروم بشه (۱ = بدون تغییر)
@export_range(0.0, 1.0) var slow_min_volume: float = 0.5
@export_group("")

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var sondattak: AudioStreamPlayer2D = $Sond_Attak
@onready var hitbox: Area2D = $HitBox
@onready var feet_shape: CollisionShape2D = $body
@onready var walk_grass: AudioStreamPlayer2D = $Walk_Grass
@onready var walk_rock: AudioStreamPlayer2D = $Walk_Rock

enum State { NORMAL, ATTACK }
enum Ground { GRASS, ROCK }

var state: State = State.NORMAL
var facing: String = "Done"   # Up / Done / R

## ضریب سرعت فعلی. ۱ = سرعت عادی، ۰٫۳ = خیلی کند
var speed_multiplier: float = 1.0
## هر چیزی که پلیر رو کند کرده: { نود: ضریب }. مثلاً { slime: 0.35 }
var slow_sources: Dictionary = {}

## ۰ تا ۱: صدای راه رفتن روی چمن / سنگ چقدر "روشنه" (برای وارد و خارج شدن نرم)
var _grass_fade: float = 0.0
var _rock_fade: float = 0.0
var _ground_layer: TileMapLayer
var _ground_search_done: bool = false


func _ready() -> void:
	# بدون گراویتی و بدون "زمین/سقف" -> حالت top-down
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	# اسلایم از روی این گروه می‌فهمه که ما پلیر هستیم
	add_to_group("player")
	# برگ‌های درخت از روی این گروه می‌فهمن باید برای ما کم‌رنگ بشن
	add_to_group("see_through")

	_setup_inputs()

	# انیمیشن‌های حمله نباید لوپ بشن، وگرنه animation_finished صدا زده نمیشه
	for anim in ["Attak_Up", "Attak_Done", "Attak_R"]:
		sprite.sprite_frames.set_animation_loop(anim, false)

	sprite.animation_finished.connect(_on_animation_finished)

	# HitBox فقط موقع حمله روشنه، وگرنه هر دشمنی کنارت بود همیشه ضربه می‌خورد
	hitbox.monitoring = false
	hitbox.body_entered.connect(_on_hitbox_body_entered)
	_update_hitbox()

	# صدای راه رفتن باید تکرار بشه (فایل‌ها ۱۰ ثانیه‌ان و لوپ نیستن)
	for sound in [walk_grass, walk_rock]:
		var mp3 := sound.stream as AudioStreamMP3
		if mp3:
			mp3.loop = true

	_play("Ista_" + facing)


func _physics_process(delta: float) -> void:
	_update_speed_multiplier(delta)

	match state:
		State.NORMAL:
			_handle_movement()
			if Input.is_action_just_pressed("attack"):
				_start_attack()
		State.ATTACK:
			# موقع حمله جا می‌ایسته
			velocity = Vector2.ZERO
			move_and_slide()

	_update_footsteps(delta)


# ---------------------------------------------------------------- حرکت

func _handle_movement() -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if dir == Vector2.ZERO:
		velocity = Vector2.ZERO
		sprite.speed_scale = 1.0
		_play("Ista_" + facing)
	else:
		velocity = dir * speed * speed_multiplier   # get_vector خودش نرمال می‌کنه، پس قطری سریع‌تر نمیشه
		_update_facing(dir)
		sprite.speed_scale = speed_multiplier if slow_animation else 1.0
		_play("Run_" + facing)

	move_and_slide()


func _update_facing(dir: Vector2) -> void:
	var has_x := absf(dir.x) > 0.01
	var has_y := absf(dir.y) > 0.01

	if has_x and (not has_y or diagonal_uses_side):
		# راست، چپ، و (اگه فعال باشه) قطری‌ها
		facing = "R"
		sprite.flip_h = dir.x < 0.0
	else:
		# فقط بالا / فقط پایین (یا قطری وقتی diagonal_uses_side خاموشه)
		facing = "Up" if dir.y < 0.0 else "Done"
		sprite.flip_h = false

	_update_hitbox()


# ---------------------------------------------------------------- حمله

func _start_attack() -> void:
	state = State.ATTACK
	sondattak.play()
	velocity = Vector2.ZERO
	sprite.speed_scale = 1.0   # حمله همیشه با سرعت عادی پخش بشه
	sprite.play("Attak_" + facing)
	hitbox.set_deferred("monitoring", true)   # HitBox رو روشن کن


func _on_animation_finished() -> void:
	if state == State.ATTACK:
		state = State.NORMAL
		hitbox.set_deferred("monitoring", false)   # HitBox رو خاموش کن


# ---------------------------------------------------------------- کند شدن (لزجی)

## یه چیز (مثل اسلایم) می‌گه "تا وقتی توی من هستی، سرعتت بشه factor برابر"
## اسلایم تا وقتی پلیر توشه هر فریم این تابع رو صدا می‌زنه
func set_slow(source: Node, factor: float) -> void:
	slow_sources[source] = factor


## اون چیز می‌گه "دیگه توی من نیستی"
func clear_slow(source: Node) -> void:
	slow_sources.erase(source)


func _update_speed_multiplier(delta: float) -> void:
	# منبع‌هایی که از بازی پاک شدن (مثلاً اسلایم مرده) رو دور بنداز
	for source in slow_sources.keys():
		if not is_instance_valid(source):
			slow_sources.erase(source)

	# اگه چند تا لزجی همزمان باشه، کندترینش حساب میشه
	var target_multiplier := 1.0
	for factor in slow_sources.values():
		target_multiplier = minf(target_multiplier, factor)

	# رفتن توی لزجی سریعه، ولی بیرون اومدن آروم و نرمه
	var rate := slow_in_rate if target_multiplier < speed_multiplier else slow_out_rate
	speed_multiplier = move_toward(speed_multiplier, target_multiplier, rate * delta)


# ---------------------------------------------------------------- صدای راه رفتن

## هر فریم: بر اساس اینکه راه میری یا نه و روی چه زمینی هستی، صدای مناسب رو نرم روشن/خاموش می‌کنه
func _update_footsteps(delta: float) -> void:
	# فقط وقتی واقعاً داریم جابه‌جا میشیم (نه وقتی چسبیدیم به دیوار یا داریم حمله می‌کنیم)
	var walking := state == State.NORMAL and get_real_velocity().length() >= footstep_min_speed

	var ground := _get_ground()
	var step := delta / maxf(footstep_fade_time, 0.01)
	_grass_fade = move_toward(_grass_fade, 1.0 if walking and ground == Ground.GRASS else 0.0, step)
	_rock_fade = move_toward(_rock_fade, 1.0 if walking and ground == Ground.ROCK else 0.0, step)

	# توی لزجی (speed_multiplier کمتر از ۱) صدا کلفت‌تر و آروم‌تر میشه.
	# چون speed_multiplier خودش نرم برمی‌گرده، صدا هم نرم به حالت عادی برمی‌گرده
	var slow := clampf(speed_multiplier, 0.0, 1.0)
	var pitch := lerpf(slow_min_pitch, 1.0, slow)
	var loudness := lerpf(slow_min_volume, 1.0, slow)

	_apply_step_sound(walk_grass, _grass_fade, grass_volume_db, pitch, loudness)
	_apply_step_sound(walk_rock, _rock_fade, rock_volume_db, pitch, loudness)


func _apply_step_sound(sound: AudioStreamPlayer2D, fade: float, base_db: float, pitch: float, loudness: float) -> void:
	if fade <= 0.0:
		if sound.playing:
			sound.stop()
		return

	if not sound.playing:
		# هر بار از یه نقطه‌ی رندوم فایل شروع کن، نه از اول
		sound.play(_random_start(sound))
	sound.pitch_scale = pitch
	sound.volume_db = base_db + linear_to_db(fade * loudness)


## یه نقطه‌ی شروع رندوم توی فایل صدا برمی‌گردونه (برای چمن و سنگ)
func _random_start(sound: AudioStreamPlayer2D) -> float:
	if sound.stream == null:
		return 0.0
	var length := sound.stream.get_length()
	# ۱ ثانیه از آخر فایل رو کنار می‌ذاریم که شروع رندوم نیفته درست آخر فایل
	return randf_range(0.0, maxf(length - 1.0, 0.0))


## زیر پای پلیر چه زمینیه؟ (از روی شماره‌ی سورس تایل توی TileMapLayer زمین)
func _get_ground() -> Ground:
	# اولین بار لایه‌ی زمین رو با اسمش پیدا کن و نگه دار
	if not is_instance_valid(_ground_layer) and not _ground_search_done:
		_ground_search_done = true
		_ground_layer = get_tree().current_scene.find_child(ground_layer_name, true, false) as TileMapLayer
		if _ground_layer == null:
			push_warning("لایه‌ی زمین پیدا نشد: " + str(ground_layer_name))

	if _ground_layer == null:
		return Ground.GRASS

	# از موقعیت پاهای پلیر (نود body) استفاده می‌کنیم، نه وسط اسپرایت
	var cell := _ground_layer.local_to_map(_ground_layer.to_local(feet_shape.global_position))
	if _ground_layer.get_cell_source_id(cell) in rock_source_ids:
		return Ground.ROCK
	return Ground.GRASS


# ---------------------------------------------------------------- هیت‌باکس

## HitBox رو بر اساس جهتی که پلیر بهش نگاه می‌کنه جابه‌جا می‌کنه
func _update_hitbox() -> void:
	match facing:
		"R":
			var pos := hitbox_right
			if sprite.flip_h:        # رو به چپه -> آینه کن
				pos.x = -pos.x
			hitbox.position = pos
		"Up":
			hitbox.position = hitbox_up
		"Done":
			hitbox.position = hitbox_down


## وقتی یه بدنه (مثلاً دشمن) وارد HitBox شد صدا زده میشه
func _on_hitbox_body_entered(body: Node2D) -> void:
	if body == self:
		return
	# هر چیزی که تابع take_damage داشته باشه (مثل اسلایم) ضربه می‌خوره
	if body.has_method("take_damage"):
		body.take_damage(1, global_position)


# ---------------------------------------------------------------- کمکی‌ها

func _play(anim: String) -> void:
	if sprite.animation != anim:
		sprite.play(anim)
	elif not sprite.is_playing():
		sprite.play(anim)


## اکشن‌ها رو خودش می‌سازه که لازم نباشه توی Project Settings > Input Map بری.
## (اگه خودت اکشن‌هایی با همین اسم‌ها ساخته باشی، دست نمی‌زنه)
func _setup_inputs() -> void:
	_add_action("move_left",  [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("move_up",    [KEY_W, KEY_UP])
	_add_action("move_down",  [KEY_S, KEY_DOWN])
	_add_action("attack",     [KEY_SPACE, KEY_J])


func _add_action(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

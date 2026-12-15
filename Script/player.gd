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
@export_group("")

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var sondattak: AudioStreamPlayer2D = $Sond_Attak
@onready var hitbox: Area2D = $HitBox

enum State { NORMAL, ATTACK }

var state: State = State.NORMAL
var facing: String = "Done"   # Up / Done / R


func _ready() -> void:
	# بدون گراویتی و بدون "زمین/سقف" -> حالت top-down
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	# اسلایم از روی این گروه می‌فهمه که ما پلیر هستیم
	add_to_group("player")

	_setup_inputs()

	# انیمیشن‌های حمله نباید لوپ بشن، وگرنه animation_finished صدا زده نمیشه
	for anim in ["Attak_Up", "Attak_Done", "Attak_R"]:
		sprite.sprite_frames.set_animation_loop(anim, false)

	sprite.animation_finished.connect(_on_animation_finished)

	# HitBox فقط موقع حمله روشنه، وگرنه هر دشمنی کنارت بود همیشه ضربه می‌خورد
	hitbox.monitoring = false
	hitbox.body_entered.connect(_on_hitbox_body_entered)
	_update_hitbox()

	_play("Ista_" + facing)


func _physics_process(_delta: float) -> void:
	match state:
		State.NORMAL:
			_handle_movement()
			if Input.is_action_just_pressed("attack"):
				_start_attack()
		State.ATTACK:
			# موقع حمله جا می‌ایسته
			velocity = Vector2.ZERO
			move_and_slide()


# ---------------------------------------------------------------- حرکت

func _handle_movement() -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if dir == Vector2.ZERO:
		velocity = Vector2.ZERO
		_play("Ista_" + facing)
	else:
		velocity = dir * speed   # get_vector خودش نرمال می‌کنه، پس قطری سریع‌تر نمیشه
		_update_facing(dir)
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
	sprite.play("Attak_" + facing)
	hitbox.set_deferred("monitoring", true)   # HitBox رو روشن کن


func _on_animation_finished() -> void:
	if state == State.ATTACK:
		state = State.NORMAL
		hitbox.set_deferred("monitoring", false)   # HitBox رو خاموش کن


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

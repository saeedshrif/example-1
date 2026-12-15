extends CharacterBody2D

## اسلایم: وقتی پلیر وارد Sight بشه دنبالش میاد، نزدیک بدنش می‌ایسته،
## ضربه می‌خوره (قرمز میشه، عقب می‌افته، نوار جون کم میشه) و آخرش می‌میره و محو میشه.

# ---------------------------------------------------------------- تنظیمات (توی Inspector)

@export var max_health: int = 5

@export_group("Chase")
## سرعت دنبال کردن پلیر
@export var chase_speed: float = 100.0
## فاصله‌ای که اسلایم از بدن پلیر می‌ایسته (پیکسل، مرکز تا مرکز).
## بیشتر = دورتر می‌ایسته. کمتر = نزدیک‌تر
@export var stop_distance: float = 60.0

@export_group("Hit Effect")
## رنگی که موقع ضربه روی اسپرایت میاد
@export var hit_color: Color = Color(1.0, 0.2, 0.2)
## چقدر قرمز بشه (۰ = هیچی، ۱ = کاملاً قرمز)
@export_range(0.0, 1.0) var hit_flash_strength: float = 0.7
## چند ثانیه طول بکشه تا رنگ به حالت اول برگرده
@export var hit_flash_time: float = 0.35

@export_group("Knockback")
## قدرت پرتاب شدن به عقب
@export var knockback_force: float = 350.0
## هر چی بیشتر باشه زودتر می‌ایسته (یعنی کمتر عقب میره)
@export var knockback_friction: float = 1000.0
## بعد از هر ضربه چند ثانیه ضربه‌ی تازه اثر نکنه
@export var invincible_time: float = 0.2

@export_group("Death")
## بعد از اینکه آخرین فریم مرگ ثابت موند، چند ثانیه طول بکشه تا اسلایم محو بشه.
## اگه ۰ بذاری یهو پاک میشه
@export var fade_duration: float = 1.0
@export_group("")

# ---------------------------------------------------------------- متغیرها

## اسم CollisionShape2D بدن پلیر. اسلایم به سمت این می‌ره
const TARGET_SHAPE_NAME := "body"

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D
@onready var sight: Area2D = $Sight
@onready var health_bar = $Healts

var health: int
var is_dead: bool = false
var invincible_left: float = 0.0

## پلیری که دنبالشه. وقتی null باشه یعنی کسی توی Sight نیست
var target: Node2D = null
## وقتی به فاصله‌ی مناسب از پلیر رسید true میشه (بعداً برای حمله ازش استفاده می‌کنیم)
var target_in_reach: bool = false

## سرعت پرتاب شدن به خاطر ضربه (جدا از سرعت دنبال کردن)
var knockback_velocity: Vector2 = Vector2.ZERO

var flash_material: ShaderMaterial
var flash_tween: Tween


# ---------------------------------------------------------------- شروع

func _ready() -> void:
	health = max_health

	# بدون گراویتی، حالت top-down
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	# انیمیشن مرگ نباید لوپ بشه، وگرنه animation_finished صدا زده نمیشه
	sprite.sprite_frames.set_animation_loop("Die", false)
	sprite.animation_finished.connect(_on_animation_finished)

	# Sight: وقتی کسی وارد/خارج دایره‌ی بزرگ شد خبر می‌ده
	sight.body_entered.connect(_on_sight_body_entered)
	sight.body_exited.connect(_on_sight_body_exited)

	_setup_flash_material()
	_update_health_bar()


## یه شیدر کوچیک می‌سازه که رنگ اسپرایت رو به سمت قرمز می‌بره.
## (modulate نمی‌تونه یه اسلایم سبز رو قرمز کنه، چون فقط رنگ رو "ضرب" می‌کنه)
## هر اسلایم متریال خودش رو داره، پس فقط اسلایمی که ضربه خورده قرمز میشه.
func _setup_flash_material() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;

uniform vec4 flash_color : source_color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash_amount);
}
"""
	flash_material = ShaderMaterial.new()
	flash_material.shader = shader
	flash_material.set_shader_parameter("flash_color", hit_color)
	flash_material.set_shader_parameter("flash_amount", 0.0)
	sprite.material = flash_material


# ---------------------------------------------------------------- دیدن پلیر (Sight)

func _on_sight_body_entered(body: Node2D) -> void:
	# فقط پلیر برامون مهمه (پلیر توی player.gd خودش رو عضو گروه "player" می‌کنه)
	if is_dead or not body.is_in_group("player"):
		return
	target = body


func _on_sight_body_exited(body: Node2D) -> void:
	# اگه همون پلیری که دنبالش بودیم از دایره رفت بیرون، دیگه دنبالش نرو
	if body == target:
		target = null


# ---------------------------------------------------------------- هر فریم

func _physics_process(delta: float) -> void:
	if invincible_left > 0.0:
		invincible_left -= delta

	# سرعت پرتاب شدن کم‌کم به صفر می‌رسه
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, knockback_friction * delta)

	# سرعت نهایی = دنبال کردن + پرتاب شدن
	velocity = _get_chase_velocity(delta) + knockback_velocity
	move_and_slide()


## سرعتی که اسلایم برای رسیدن به پلیر لازم داره (یا صفر اگه نباید حرکت کنه)
func _get_chase_velocity(delta: float) -> Vector2:
	target_in_reach = false

	if is_dead or not is_instance_valid(target):
		return Vector2.ZERO

	# تا وقتی داره پرتاب میشه گیج می‌مونه و دنبال نمیاد
	if knockback_velocity != Vector2.ZERO:
		return Vector2.ZERO

	var to_target := _get_target_point() - global_position
	var distance := to_target.length()

	# به فاصله‌ی مناسب رسیده -> بایست (اینجا بعداً حمله میاد)
	if distance <= stop_distance + 2.0:
		target_in_reach = true
		return Vector2.ZERO

	# این min باعث میشه از نقطه‌ی توقف رد نشه و لرزش نکنه
	var speed := minf(chase_speed, (distance - stop_distance) / delta)
	return to_target.normalized() * speed


## نقطه‌ای که اسلایم به سمتش می‌ره: وسط CollisionShape2D با اسم "body" توی پلیر
func _get_target_point() -> Vector2:
	var body_shape := target.get_node_or_null(TARGET_SHAPE_NAME) as Node2D
	if body_shape:
		return body_shape.global_position
	return target.global_position


# ---------------------------------------------------------------- ضربه خوردن

## پلیر این تابع رو صدا می‌زنه.
## source_position = جایی که ضربه ازش اومده، برای اینکه بدونیم به کدوم سمت پرت بشیم
func take_damage(amount: int = 1, source_position: Vector2 = Vector2.INF) -> void:
	if is_dead or invincible_left > 0.0:
		return

	health = maxi(health - amount, 0)
	invincible_left = invincible_time

	_update_health_bar()
	_play_hit_flash()
	_apply_knockback(source_position)

	if health <= 0:
		_die()


func _update_health_bar() -> void:
	if health_bar:
		health_bar.set_health(health, max_health)


func _play_hit_flash() -> void:
	# اگه افکت قبلی هنوز در حال اجراست، قطعش کن
	if flash_tween and flash_tween.is_valid():
		flash_tween.kill()

	flash_material.set_shader_parameter("flash_amount", hit_flash_strength)
	flash_tween = create_tween()
	flash_tween.tween_property(flash_material, "shader_parameter/flash_amount", 0.0, hit_flash_time)


func _apply_knockback(source_position: Vector2) -> void:
	if source_position == Vector2.INF:
		return   # نمی‌دونیم ضربه از کجا اومده
	var direction := (global_position - source_position).normalized()
	knockback_velocity = direction * knockback_force


# ---------------------------------------------------------------- مرگ

func _die() -> void:
	is_dead = true
	target = null
	# برخورد رو خاموش کن تا جسد جلوی پلیر رو نگیره و دوباره ضربه نخوره.
	# set_deferred چون این تابع از داخل سیگنال فیزیک صدا زده میشه
	collision.set_deferred("disabled", true)
	sight.set_deferred("monitoring", false)
	sprite.play("Die")


func _on_animation_finished() -> void:
	if not is_dead:
		return
	sprite.pause()   # روی آخرین فریم مرگ ثابت بمونه
	_fade_out_and_remove()


func _fade_out_and_remove() -> void:
	if fade_duration <= 0.0:
		queue_free()
		return

	# modulate:a یعنی فقط شفافیت. چون روی خود اسلایم اعمال میشه،
	# اسپرایت و نوار جون هر دو با هم محو میشن
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, fade_duration)
	tween.tween_callback(queue_free)

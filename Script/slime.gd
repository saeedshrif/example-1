extends CharacterBody2D

## اسلایم: ضربه می‌خوره، قرمز میشه، عقب می‌افته و بعد از چند ضربه می‌میره

# ---------------------------------------------------------------- تنظیمات (توی Inspector)

@export var max_health: int = 5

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
## اگه true باشه بعد از انیمیشن مرگ اسلایم پاک میشه
@export var remove_after_death: bool = true
@export_group("")

# ---------------------------------------------------------------- متغیرها

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D

var health: int
var is_dead: bool = false
var invincible_left: float = 0.0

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

	_setup_flash_material()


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


# ---------------------------------------------------------------- هر فریم

func _physics_process(delta: float) -> void:
	if invincible_left > 0.0:
		invincible_left -= delta

	# سرعت پرتاب شدن کم‌کم به صفر می‌رسه
	velocity = velocity.move_toward(Vector2.ZERO, knockback_friction * delta)
	move_and_slide()


# ---------------------------------------------------------------- ضربه خوردن

## پلیر این تابع رو صدا می‌زنه.
## source_position = جایی که ضربه ازش اومده، برای اینکه بدونیم به کدوم سمت پرت بشیم
func take_damage(amount: int = 1, source_position: Vector2 = Vector2.INF) -> void:
	if is_dead or invincible_left > 0.0:
		return

	health -= amount
	invincible_left = invincible_time

	_play_hit_flash()
	_apply_knockback(source_position)

	if health <= 0:
		_die()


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
	velocity = direction * knockback_force


# ---------------------------------------------------------------- مرگ

func _die() -> void:
	is_dead = true
	# برخورد رو خاموش کن تا جسد جلوی پلیر رو نگیره و دوباره ضربه نخوره.
	# set_deferred چون این تابع از داخل سیگنال فیزیک صدا زده میشه
	collision.set_deferred("disabled", true)
	sprite.play("Die")


func _on_animation_finished() -> void:
	if is_dead and remove_after_death:
		queue_free()

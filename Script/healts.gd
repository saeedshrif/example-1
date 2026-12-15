extends Node2D

## نوار جون: Healts_Up (پر) روی Healts_Done (خالی) قرار گرفته.
## برای کم و زیاد کردن نوار، عرض region مربوط به Healts_Up رو عوض می‌کنیم.

@onready var fill: Sprite2D = $Healts_Up

## عرض کامل نوار (همون ۱۸ پیکسل) که از خود عکس خونده میشه
var full_width: float


func _ready() -> void:
	full_width = fill.texture.get_width()


## ratio بین ۰ تا ۱ هست: ۱ = پر، ۰٫۵ = نصفه، ۰ = خالی
func set_ratio(ratio: float) -> void:
	ratio = clampf(ratio, 0.0, 1.0)

	# گرد می‌کنیم تا لبه‌ی نوار روی پیکسل بیفته و تار نشه
	var width := roundf(full_width * ratio)

	if width <= 0.0:
		fill.visible = false   # عرض صفر ممکنه درست نمایش داده نشه، پس قایمش می‌کنیم
		return

	fill.visible = true
	fill.region_rect = Rect2(0, 0, width, fill.texture.get_height())


## میانبر: جون فعلی و حداکثر جون رو بده
func set_health(current: int, maximum: int) -> void:
	set_ratio(float(current) / float(maximum))

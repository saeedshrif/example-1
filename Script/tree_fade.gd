extends TileMapLayer

## برگ‌های درخت وقتی پلیر (یا اسلایم) نزدیکشونه کم‌رنگ میشن تا بدنش از پشتشون دیده بشه.
## "برگ" یعنی هر تایلی که توی TileSet براش Z Index بیشتر از صفر گذاشتی (تنه Z Index نداره، پس محو نمیشه).

## هر نودی که توی این گروه باشه باعث محو شدن برگ‌های اطرافش میشه
@export var reveal_group: StringName = &"see_through"
## داخل این فاصله (پیکسل) برگ‌ها به کم‌ترین شفافیت می‌رسن
@export var inner_radius: float = 40.0
## بیرون این فاصله برگ‌ها کاملاً مات هستن. بین این دو عدد کم‌کم محو میشن
@export var outer_radius: float = 90.0
## کم‌ترین شفافیت برگ‌ها. ۰ = کاملاً نامرئی، ۱ = بدون محو شدن
@export_range(0.0, 1.0) var min_alpha: float = 0.25
## نودی که کمتر از این مقدار (پیکسل) جابه‌جا شده باشه، دوباره حساب نمیشه (برای سبک بودن بازی)
@export var update_distance: float = 3.0

## آخرین موقعیتی که برای هر نود حساب کردیم: { نود: موقعیت }
var _tracked: Dictionary = {}


func _process(_delta: float) -> void:
	var need_update := false
	var alive := {}

	for node in get_tree().get_nodes_in_group(reveal_group):
		if not node is Node2D:
			continue
		alive[node] = true
		var pos: Vector2 = node.global_position
		if not _tracked.has(node) or _tracked[node].distance_to(pos) >= update_distance:
			_tracked[node] = pos
			need_update = true

	# نودی که از گروه یا بازی رفته (مثلاً اسلایم مرده)
	for node in _tracked.keys():
		if not alive.has(node):
			_tracked.erase(node)
			need_update = true

	if need_update:
		notify_runtime_tile_data_update()


## گودوت برای هر تایل می‌پرسه: "این تایل رو موقع بازی تغییر بدم؟"
## فقط تایل‌های برگ (Z Index > 0) رو تغییر میدیم
func _use_tile_data_runtime_update(coords: Vector2i) -> bool:
	var data := get_cell_tile_data(coords)
	return data != null and data.z_index > 0


## اگه جواب بالا true بود، گودوت اینجا اجازه میده رنگ همین یه تایل رو عوض کنیم
func _tile_data_runtime_update(coords: Vector2i, tile_data: TileData) -> void:
	var tile_pos := to_global(map_to_local(coords))
	var alpha := 1.0

	for pos in _tracked.values():
		var distance := tile_pos.distance_to(pos)
		# ۰ وقتی نزدیکه ... ۱ وقتی دوره، با انتقال نرم بینشون
		var t := smoothstep(inner_radius, outer_radius, distance)
		alpha = minf(alpha, lerpf(min_alpha, 1.0, t))

	tile_data.modulate = Color(1.0, 1.0, 1.0, alpha)

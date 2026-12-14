extends Node
## Quest Pro 眼動與臉部表情：概念參考 metaface-utilities（BlinkHelper／EyeGaze／FaceExpression 除錯面板），以 GDScript 重寫。
## 來源：
##  - 眼動注視：OpenXR XR_EXT_eye_gaze_interaction（Player 建立 /user/eyes_ext 追蹤器後把注視射線交給這裡）
##  - 臉部表情：XRServer 的 XRFaceTracker（Quest 由 godot_openxr_vendors 的臉部追蹤擴充提供）
##  - 模擬：沒有頭戴裝置時（或設定開啟），用程式產生眨眼／表情，注視點跟著滑鼠——虛擬測試用範例

signal blinked(closed_ms: float)     # OnBlink：在 max_closed 秒內閉眼又睜開
signal eyes_closed                   # OnEyeClosed
signal eyes_opened                   # OnEyeOpen

## 眨眼參數（同 BlinkParameters：表情＋門檻，預設左右眼閉合 0.5）
var blink_params := [[XRFaceTracker.FT_EYE_CLOSED_LEFT, 0.5], [XRFaceTracker.FT_EYE_CLOSED_RIGHT, 0.5]]
var max_closed := 0.6                # maxEyesClosedTime（秒）

## 面板上顯示的表情（Unified Expressions → 中文）
const SHOWN := [
	["FT_EYE_CLOSED_LEFT", "左眼閉合"], ["FT_EYE_CLOSED_RIGHT", "右眼閉合"],
	["FT_EYE_WIDE_LEFT", "左眼睜大"], ["FT_EYE_WIDE_RIGHT", "右眼睜大"],
	["FT_EYE_SQUINT_LEFT", "左眼瞇"], ["FT_EYE_SQUINT_RIGHT", "右眼瞇"],
	["FT_EYE_LOOK_UP_LEFT", "左眼往上"], ["FT_EYE_LOOK_DOWN_LEFT", "左眼往下"],
	["FT_EYE_LOOK_IN_LEFT", "左眼往內"], ["FT_EYE_LOOK_OUT_LEFT", "左眼往外"],
	["FT_BROW_INNER_UP_LEFT", "左內眉上揚"], ["FT_BROW_INNER_UP_RIGHT", "右內眉上揚"],
	["FT_BROW_LOWERER_LEFT", "左眉下壓"], ["FT_BROW_LOWERER_RIGHT", "右眉下壓"],
	["FT_CHEEK_PUFF_LEFT", "左頰鼓起"], ["FT_CHEEK_PUFF_RIGHT", "右頰鼓起"],
	["FT_CHEEK_SUCK_LEFT", "左頰內吸"], ["FT_CHEEK_SUCK_RIGHT", "右頰內吸"],
	["FT_NOSE_SNEER_LEFT", "左鼻皺"], ["FT_NOSE_SNEER_RIGHT", "右鼻皺"],
	["FT_JAW_OPEN", "張嘴（下顎）"], ["FT_JAW_LEFT", "下顎往左"], ["FT_JAW_RIGHT", "下顎往右"],
	["FT_MOUTH_SMILE_LEFT", "左嘴角微笑"], ["FT_MOUTH_SMILE_RIGHT", "右嘴角微笑"],
	["FT_MOUTH_FROWN_LEFT", "左嘴角下垂"], ["FT_MOUTH_FROWN_RIGHT", "右嘴角下垂"],
	["FT_LIP_PUCKER_UPPER_LEFT", "嘟嘴"], ["FT_LIP_FUNNEL_UPPER_LEFT", "嘴唇成漏斗"],
	["FT_MOUTH_PRESS_LEFT", "抿嘴"], ["FT_TONGUE_OUT", "吐舌"], ["FT_MOUTH_CLOSED", "閉嘴"],
]

var source := "none"                 # xr / sim / none
var weights := PackedFloat32Array()   # 依 XRFaceTracker 的 FT_* 索引
var gaze_valid := false
var gaze_origin := Vector3.ZERO      # 世界座標
var gaze_dir := Vector3.FORWARD
var gaze_hit := Vector3.ZERO         # Player 算出的注視落點
var gaze_from_eyes := false          # true＝真的眼動追蹤；false＝頭部方向／滑鼠代替
var blink_log: Array = []            # [{"kind":"closed|open|blink","ms":..}]，最新在前
var blink_count := 0
var _closed := false
var _closed_at := 0.0
var _sim_t := 0.0
var _sim_next_blink := 2.0
var _sim_blink_left := 0.0
var _idx := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	weights.resize(XRFaceTracker.FT_MAX)
	for e in ClassDB.class_get_enum_constants("XRFaceTracker", "BlendShapeEntry"):
		_idx[e] = ClassDB.class_get_integer_constant("XRFaceTracker", e)


func index_of(ft_name: String) -> int:
	return int(_idx.get(ft_name, -1))


func weight(ft_name: String) -> float:
	var i := index_of(ft_name)
	return weights[i] if i >= 0 and i < weights.size() else 0.0


func _face_tracker() -> XRFaceTracker:
	var ts: Dictionary = XRServer.get_trackers(XRServer.TRACKER_FACE)
	for k in ts:
		var t = ts[k]
		if t is XRFaceTracker:
			return t
	return null


func _process(dt: float) -> void:
	var ft := _face_tracker()
	if ft and not App.settings.sim_face:
		source = "xr"
		var bs := ft.blend_shapes
		for i in mini(bs.size(), weights.size()):
			weights[i] = bs[i]
	elif App.settings.sim_face or not App.xr:
		source = "sim"
		_simulate(dt)
	else:
		source = "none"
	_update_blink()


## 模擬資料：自然眨眼（2～5 秒一次）、緩慢變化的表情
func _simulate(dt: float) -> void:
	_sim_t += dt
	_sim_next_blink -= dt
	if _sim_next_blink <= 0.0:
		_sim_blink_left = randf_range(0.12, 0.25)
		_sim_next_blink = randf_range(2.0, 5.0)
	var closed := 0.0
	if _sim_blink_left > 0.0:
		_sim_blink_left -= dt
		closed = 0.95
	var t := _sim_t
	weights.fill(0.0)
	_setw("FT_EYE_CLOSED_LEFT", closed)
	_setw("FT_EYE_CLOSED_RIGHT", closed)
	_setw("FT_MOUTH_SMILE_LEFT", 0.25 + 0.25 * sin(t * 0.7))
	_setw("FT_MOUTH_SMILE_RIGHT", 0.25 + 0.25 * sin(t * 0.7 + 0.2))
	_setw("FT_JAW_OPEN", maxf(0.0, sin(t * 1.3)) * 0.3)
	_setw("FT_BROW_INNER_UP_LEFT", maxf(0.0, sin(t * 0.4)) * 0.4)
	_setw("FT_BROW_INNER_UP_RIGHT", maxf(0.0, sin(t * 0.4)) * 0.4)
	_setw("FT_CHEEK_PUFF_LEFT", maxf(0.0, sin(t * 0.23 - 2.0)) * 0.5)
	_setw("FT_EYE_LOOK_UP_LEFT", maxf(0.0, sin(t * 0.9)) * 0.3)
	_setw("FT_EYE_LOOK_OUT_LEFT", maxf(0.0, cos(t * 0.6)) * 0.3)


func _setw(ft_name: String, v: float) -> void:
	var i := index_of(ft_name)
	if i >= 0:
		weights[i] = clampf(v, 0.0, 1.0)


## BlinkHelper：所有參數都超過門檻＝閉眼；閉眼時間在 max_closed 內又睜開＝一次眨眼
func _update_blink() -> void:
	if source == "none":
		return
	var all_closed := true
	for p in blink_params:
		var i: int = p[0]
		if weights[i] < float(p[1]):
			all_closed = false
			break
	var now := Time.get_ticks_msec() / 1000.0
	if all_closed and not _closed:
		_closed = true
		_closed_at = now
		_log("closed", 0.0)
		eyes_closed.emit()
	elif not all_closed and _closed:
		_closed = false
		var ms := (now - _closed_at) * 1000.0
		_log("open", 0.0)
		eyes_opened.emit()
		if ms <= max_closed * 1000.0:
			blink_count += 1
			_log("blink", ms)
			blinked.emit(ms)


func _log(kind: String, ms: float) -> void:
	blink_log.push_front({"kind": kind, "ms": ms})
	if blink_log.size() > 24:
		blink_log.resize(24)


func is_closed() -> bool:
	return _closed


func source_text() -> String:
	match source:
		"xr": return "Quest Pro 臉部追蹤"
		"sim": return "模擬資料（虛擬測試範例）"
	return "沒有臉部追蹤資料（需 Quest Pro 並允許「臉部追蹤」權限）"

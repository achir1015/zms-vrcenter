class_name Lay
## 學習中心的平面配置（公尺）。建築 30×18，三層，每層 4.5 m；正面（+Z）朝山谷。
##   一樓：會議室（西北）、休息空間區（西南）、學習中心簡介區（中央後牆）、音樂欣賞區（東北）、
##         學習資源入口（東南）、觀景台（東側戶外平台）
##   二樓：護理實作3D教室（西北）、護理影音學習教室（中北）、電影播放室（西南）、學科測驗區（東南）
##   三樓：遊戲活動空間（知識投籃、眼動反應遊戲、Quest Pro 感測實驗室）

const FH := 4.5
const X0 := -15.0
const X1 := 15.0
const Z0 := -9.0
const Z1 := 9.0
const SLAB := 0.3
## 樓梯：x 12.4～14.6，從 z=0（下）往 -z 上到 z=-7.5
const ST_X0 := 12.4
const ST_X1 := 14.6
const ST_Z0 := -7.5
const ST_Z1 := 0.0

## 地點：名稱、樓層、站立點、面向（度，0＝面向 -Z，90＝面向 -X）
const SPOTS := {
	"entrance": {"name": "大門入口", "floor": 0, "pos": Vector3(0, 0, 7.2), "yaw": 0.0},
	"outside": {"name": "戶外廣場", "floor": 0, "pos": Vector3(-3, 0, 22), "yaw": 8.0},
	"intro": {"name": "學習中心簡介區", "floor": 0, "pos": Vector3(0, 0, -3.6), "yaw": 0.0},
	"meeting": {"name": "會議室", "floor": 0, "pos": Vector3(-8.0, 0, -3.0), "yaw": 70.0},
	"lounge": {"name": "休息空間區", "floor": 0, "pos": Vector3(-7.5, 0, 4.5), "yaw": 60.0},
	"music": {"name": "音樂欣賞區", "floor": 0, "pos": Vector3(7.5, 0, -3.4), "yaw": 0.0},
	"portal": {"name": "學習資源入口", "floor": 0, "pos": Vector3(7.0, 0, 5.2), "yaw": -90.0},
	"balcony": {"name": "觀景台", "floor": 0, "pos": Vector3(19.5, 0, 3.0), "yaw": -120.0},
	"practice": {"name": "護理實作3D教室", "floor": 1, "pos": Vector3(-9.0, 4.5, -2.2), "yaw": 0.0},
	"media": {"name": "護理影音學習教室", "floor": 1, "pos": Vector3(2.5, 4.5, -2.4), "yaw": 0.0},
	"cinema": {"name": "電影播放室", "floor": 1, "pos": Vector3(-10.0, 4.5, 6.6), "yaw": 0.0},
	"quiz": {"name": "學科測驗區", "floor": 1, "pos": Vector3(5.0, 4.5, 4.6), "yaw": 180.0},
	"games": {"name": "遊戲活動空間", "floor": 2, "pos": Vector3(0, 9.0, 4.0), "yaw": 0.0},
	"hoops": {"name": "知識投籃", "floor": 2, "pos": Vector3(-9.0, 9.0, -2.0), "yaw": 0.0},
	"reaction": {"name": "眼動反應遊戲", "floor": 2, "pos": Vector3(1.0, 9.0, -2.6), "yaw": 0.0},
	"lab": {"name": "Quest Pro 感測實驗室", "floor": 2, "pos": Vector3(8.5, 9.0, 1.2), "yaw": -30.0},
}

const FLOORS := ["一樓 大廳", "二樓 學習教室", "三樓 遊戲活動空間"]
const FLOOR_SPOT := ["entrance", "media", "games"]


static func floor_y(f: int) -> float:
	return f * FH


static func floor_of(y: float) -> int:
	return clampi(int(floor((y + 1.0) / FH)), 0, 2)

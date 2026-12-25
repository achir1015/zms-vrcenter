extends Node
## VR 畫面分享：把頭盔看到的畫面（旁觀鏡頭）與聲音傳到管理伺服器，Windows／瀏覽器即時觀看、錄影；
## 觀看的人也能用麥克風對 VR 裡的人說話。
## 沒有人觀看時只每 2 秒送一張小畫面（讓觀看端知道有頭盔在線），有人看才以每秒 8 張傳送，省電、省效能。
## 開發：吳玉柱 先生 與 Claude AI Opus 5.5

const SIZE := Vector2i(640, 360)     # Quest 效能：多畫一次場景要省，640×360 觀看已夠清楚
const FPS_WATCH := 6.0
const RATE := 16000

var watchers := 0
var vp: SubViewport
var cam: Camera3D
var _http_frame: HTTPRequest
var _http_audio: HTTPRequest
var _http_talk: HTTPRequest
var _t := 0.0
var _talk_t := 0.0
var _audio_t := 0.0
var _busy_frame := false
var _busy_audio := false
var _busy_talk := false
var _capture: AudioEffectCapture
var _pcm := PackedByteArray()
var _talk_seq := 0
var _talk_player: AudioStreamPlayer
var _talk_gen: AudioStreamGeneratorPlayback
var _talk_until := 0.0       # 正在播放觀看端說話（這段時間不回傳聲音，避免回音）
var _src_rate := 48000.0
var _phase := 0.0
var board_vp: SubViewport   # Quest 省電分享：只畫 2D（面板畫面＋位置圖）
var board: ShareBoard
var _focus: Panel3D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = SIZE
	if App.args.has("share-w"):          # 除錯：調整分享畫面寬度（高度 16:9）
		var w := int(App.arg("share-w"))
		vp.size = Vector2i(w, w * 9 / 16)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.audio_listener_enable_3d = false
	add_child(vp)
	cam = Camera3D.new()
	cam.fov = 80.0
	cam.cull_mask &= ~Panel3D.VIS_PRIVATE     # 感測面板不分享
	cam.far = 1500.0 if not App.xr else 120.0
	vp.add_child(cam)
	if App.args.has("share-far"):        # 除錯：縮短旁觀鏡頭可見距離（少畫東西）
		cam.far = float(App.arg("share-far"))
	if App.args.has("share-noenv"):      # 除錯：旁觀鏡頭不畫天空／後製
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.75, 0.8, 0.85)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.9, 0.9, 0.9)
		cam.environment = env
	if App.args.has("share-noshadow"):   # 除錯：旁觀畫面不畫陰影
		vp.positional_shadow_atlas_size = 0
	if panel_mode():
		board_vp = SubViewport.new()
		board_vp.size = Vector2i(ShareBoard.W, ShareBoard.H)
		board_vp.disable_3d = true
		board_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if App.args.has("share-always") else SubViewport.UPDATE_DISABLED
		add_child(board_vp)
		board = ShareBoard.new()
		board_vp.add_child(board)
	_http_frame = _mk_http()
	_http_audio = _mk_http()
	_http_talk = _mk_http()
	_http_frame.request_completed.connect(_on_frame_done)
	_http_audio.request_completed.connect(func(_r, _c, _h, _b): _busy_audio = false)
	_http_talk.request_completed.connect(_on_talk_done)
	# 擷取主音軌的聲音
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.5
	AudioServer.add_bus_effect(0, _capture)
	_src_rate = AudioServer.get_mix_rate()
	# 播放觀看端的說話
	_talk_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 1.5
	_talk_player.stream = gen
	_talk_player.volume_db = 4.0
	add_child(_talk_player)
	_talk_player.play()
	_talk_gen = _talk_player.get_stream_playback()


## 省電分享：只傳面板畫面＋位置圖（--share-board 才用；Quest 當機的真正原因是 MSAA＋注視點渲染，已在 main.gd 關 MSAA，3D 分享實測 7 分鐘穩定）
func panel_mode() -> bool:
	return App.args.has("share-board")


## 學員正在看／操作的面板：雷射指著的優先，否則取面前 7 公尺內最正對的一塊
func _focus_panel(src: Camera3D) -> Panel3D:
	var pl = App.main.player if App.main else null
	if pl and pl.get("_hover_panel"):
		_focus = pl._hover_panel
		return _focus
	if src == null or App.main == null or App.main.rooms == null:
		return _focus
	var fwd := -src.global_transform.basis.z
	var best: Panel3D = null
	var bs := 0.55
	for id in App.main.rooms.panels:
		var p: Panel3D = App.main.rooms.panels[id]
		if not is_instance_valid(p) or not p.is_visible_in_tree():
			continue
		var d: Vector3 = p.global_position - src.global_position
		var dist := d.length()
		if dist > 7.0 or dist < 0.1:
			continue
		var s := fwd.dot(d / dist) - dist * 0.03
		if s > bs:
			bs = s
			best = p
	if best:
		_focus = best
	elif _focus and is_instance_valid(_focus) and _focus.global_position.distance_to(src.global_position) > 9.0:
		_focus = null
	return _focus


func _mk_http() -> HTTPRequest:
	var h := HTTPRequest.new()
	h.timeout = 4.0
	h.use_threads = not App.args.has("share-nothread")   # 除錯：不用背景執行緒送
	add_child(h)
	return h


func active() -> bool:
	if App.args.has("share-off"):         # 除錯：連線但完全不分享
		return false
	return (bool(App.settings.get("share_on", true)) or App.args.has("share-force")) and Net.status == "online" and Net.server_url != ""


func _q() -> String:
	return "?d=%s&n=%s&u=%s" % [str(App.settings.device_id).uri_encode(), _dev_name().uri_encode(), App.user_name().uri_encode()]


func _dev_name() -> String:
	return "Quest Pro" if App.xr else ("%s 電腦" % OS.get_name())


func _process(dt: float) -> void:
	if not active():
		watchers = 0
		_capture.clear_buffer()
		return
	# 旁觀鏡頭跟著使用者的頭（稍微平滑，觀看的人比較不暈）
	var src := get_viewport().get_camera_3d()
	if src and src != cam and board == null:
		var tf := src.global_transform
		cam.global_transform = cam.global_transform.interpolate_with(tf, clampf(dt * 10.0, 0.0, 1.0)) if watchers > 0 else tf
	_t -= dt
	if _t <= 0.0 and not _busy_frame:
		_t = 1.0 / float(App.arg("share-fps", str(FPS_WATCH))) if watchers > 0 else 2.0
		_grab()
	# 聲音：有人在看才送
	if watchers > 0 and not App.args.has("share-noaudio"):
		_collect_audio()
		_audio_t -= dt
		if _audio_t <= 0.0 and not _busy_audio and _pcm.size() > 0:
			_audio_t = 0.2
			_busy_audio = true
			var body := _pcm
			_pcm = PackedByteArray()
			_http_audio.request_raw(Net.server_url + "/api/share/vraudio" + _q(), PackedStringArray(["Content-Type: application/octet-stream"]), HTTPClient.METHOD_POST, body)
		_talk_t -= dt
		if _talk_t <= 0.0 and not _busy_talk:
			_talk_t = 0.25
			_busy_talk = true
			_http_talk.request(Net.server_url + "/api/share/talk" + _q() + "&since=%d" % _talk_seq)
	else:
		_capture.clear_buffer()
		_pcm.clear()


func _grab() -> void:
	_busy_frame = true
	if App.args.has("share-norender"):   # 除錯：完全不畫不讀，只保留聲音／對講
		_busy_frame = false
		watchers = 1
		return
	var out_vp: SubViewport = vp
	if board:
		var src := get_viewport().get_camera_3d()
		var yaw := src.global_rotation.y if src else 0.0
		var pos: Vector3 = App.main.player.global_position if App.main and App.main.player else Vector3.ZERO
		board.refresh(_focus_panel(src), pos, yaw, App.main.current_spot() if App.main else "")
		out_vp = board_vp
		if not App.args.has("share-always"):
			board_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif not App.args.has("share-eye"):
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	# 等兩個畫格再讀回：顯示卡已畫完，讀取時主程式不用等（避免 VR 掉格）
	for i in int(App.arg("share-wait", "2")):
		await get_tree().process_frame
	if App.args.has("share-noread"):     # 除錯：只畫不讀回
		_busy_frame = false
		if App.args.has("share-force"):
			watchers = 1
		return
	var img := (get_viewport().get_texture().get_image() if App.args.has("share-eye") else out_vp.get_texture().get_image())   # share-eye：除錯，直接讀頭盔眼睛畫面
	if img != null and App.args.has("share-eye"):
		img.resize(vp.size.x, vp.size.y)
	if img == null or not active():
		_busy_frame = false
		return
	var jpg := img.save_jpg_to_buffer(0.62 if watchers > 0 else 0.4)
	if App.args.has("share-dump"):       # 除錯：把送出的畫面存成檔案
		img.save_png(App.arg("share-dump"))
	var err := _http_frame.request_raw(Net.server_url + "/api/share/frame" + _q(), PackedStringArray(["Content-Type: image/jpeg"]), HTTPClient.METHOD_POST, jpg)
	if err != OK:
		_busy_frame = false


func _on_frame_done(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_busy_frame = false
	if code == 200:
		var d = JSON.parse_string(body.get_string_from_utf8())
		if typeof(d) == TYPE_DICTIONARY:
			var w := int(d.get("watchers", 0))
			if w != watchers:
				print("SHARE watchers=", w)
			watchers = w
	else:
		watchers = 0
	if App.args.has("share-force"):      # 除錯：假裝有人在看（無人值守壓力測試）
		watchers = maxi(watchers, 1)


## 主音軌（立體聲、44.1／48kHz）→ 16kHz 單聲道 16 位元
func _collect_audio() -> void:
	var n := _capture.get_frames_available()
	if n <= 0:
		return
	var buf := _capture.get_buffer(n)
	if Time.get_ticks_msec() / 1000.0 < _talk_until:
		return                          # 正在播觀看端的說話 → 不回傳，避免對方聽到自己的回音
	var step := _src_rate / RATE
	var out := PackedByteArray()
	out.resize(int(n / step + 2) * 2)
	var k := 0
	var i := _phase
	while i < n:
		var v: Vector2 = buf[int(i)]
		var s := clampi(int((v.x + v.y) * 0.5 * 32767.0), -32768, 32767)
		out.encode_s16(k * 2, s)
		k += 1
		i += step
	_phase = i - n
	out.resize(k * 2)
	_pcm.append_array(out)
	if _pcm.size() > RATE * 2 * 2:      # 最多累積 2 秒
		_pcm = _pcm.slice(_pcm.size() - RATE * 2 * 2)


func _on_talk_done(_r: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy_talk = false
	if code != 200:
		return
	for h in headers:
		if h.to_lower().begins_with("x-seq:"):
			var seq := int(h.substr(6).strip_edges())
			if seq < _talk_seq:            # 伺服器重開
				_talk_seq = 0
			_talk_seq = seq
	var n := body.size() / 2
	if n <= 0 or _talk_gen == null:
		return
	var frames := PackedVector2Array()
	frames.resize(n)
	for j in n:
		var s := body.decode_s16(j * 2) / 32768.0
		frames[j] = Vector2(s, s)
	if _talk_gen.can_push_buffer(n):
		_talk_gen.push_buffer(frames)
	_talk_until = Time.get_ticks_msec() / 1000.0 + float(n) / RATE + 0.4
	if not _talk_player.playing:
		_talk_player.play()
		_talk_gen = _talk_player.get_stream_playback()


func status_text() -> String:
	if not active():
		return ""
	return "・分享中 %d 人觀看" % watchers if watchers > 0 else ""

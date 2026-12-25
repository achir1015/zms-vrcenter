# 資料助秘VR研習學習中心 https://achir1015.github.io/zms-vrcenter/ 
<img width="1920" height="1005" alt="image" src="https://github.com/user-attachments/assets/833a8854-e592-4d4e-94d4-028e9e91d5bb" />
<img width="640" height="360" alt="image" src="https://github.com/user-attachments/assets/2bb500a1-0165-4b6c-86b0-960834ca1cc6" />

**[在 Meta 商店免費下載（Quest 2／3／3S／Pro）](https://www.meta.com/experiences/1158804240335843/)**

說明

https://github.com/user-attachments/assets/2dfc0c65-49e2-4da6-800d-a35d48450d32

VR內畫面分享

https://github.com/user-attachments/assets/0e023d76-d9da-4fb9-a4da-b8df03d369e9


https://github.com/user-attachments/assets/8ef67529-9945-48b7-aa8f-dfbd089abf70



Meta Quest Pro（OpenXR）的 3D VR 研習學習中心：半山腰三層樓建築，一樓會議室／休息區／簡介區（大螢幕導覽影片與 MV）／音樂欣賞／觀景台，二樓護理實作 3D／護理影音／電影播放室，三樓遊戲區；真人語音導覽、公共空間背景輕音樂。

- **VR 端**：Godot 4.7.2＋OpenXR（Quest 用相容渲染器＋眼動注視點渲染，維持每秒 72 格）
- **管理伺服器**（`server/`）：Python＋pywebview＋內附 MariaDB；帳號權限、PIN 登入、學習紀錄與成績報表
- **VR 畫面分享**：頭盔畫面＋聲音即時傳到管理電腦，可聽、可對 VR 說話、錄影、截圖；開啟「外出觀看網址」（Cloudflare 加密通道）後，Mac、iPhone、iPad、Android 與 [線上版](https://achir1015.github.io/zms-vrcenter/) 都能觀看

## 線上版

https://achir1015.github.io/zms-vrcenter/ （VR 畫面分享觀看頁；需連到自己的管理伺服器）

## 建置

- Quest：`tools/build_quest.sh`（需要 Android SDK、JDK 21、自己的簽章金鑰）
- Windows：`tools/build_win.sh`（含管理伺服器 `python server/tools/build_server.py`）
- 線上版：`python tools/make_share_online.py` → `site/share/`

影片檔（`assets/video/`）不放在這個 repo，請用 `tools/make_video.sh`、`tools/xkv2ogv.py` 自行產生。

## 授權

程式碼採 MIT 授權。`addons/godotopenxrvendors`、Noto Sans TC 字型（OFL）等第三方元件依各自授權。

開發：吳玉柱 先生 與 Claude AI Opus 5.5

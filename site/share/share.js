// VR 畫面分享：即時畫面（MJPEG）、聽 VR 聲音、對 VR 說話、錄影、截圖
// 開發：吳玉柱 先生 與 Claude AI Opus 5.5
"use strict";
const $ = (id) => document.getElementById(id);
const P = new URLSearchParams(location.search);
// 線上版（放在 GitHub Pages 等其他網站）要指定管理伺服器網址：?s=https://xxxx.trycloudflare.com
const ONLINE = !!window.ZMS_ONLINE;
if (P.get("s")) localStorage.setItem("vrs_base", P.get("s").replace(/\/+$/, "").replace(/\/share\.html.*$/, ""));
const BASE = ONLINE ? (localStorage.getItem("vrs_base") || "") : "";
const TKEY = BASE ? "vrs_t@" + BASE : "vrs_t";
const KEY = ONLINE ? "" : (P.get("k") || sessionStorage.getItem("vrs_k") || "");
if (KEY && P.get("k")) sessionStorage.setItem("vrs_k", KEY);
let TOKEN = localStorage.getItem(TKEY) || "";
let AUTH = KEY ? "k=" + encodeURIComponent(KEY) : "t=" + encodeURIComponent(TOKEN);
const RATE = 16000;

const S = { dev: "", list: [], ctx: null, listen: false, talk: false, aseq: 0, playAt: 0, vrGain: null,
            mic: null, micSrc: null, proc: null, talkBuf: [], rec: null, recChunks: [], recT0: 0, canvas: null, drawTimer: 0,
            recDest: null, micGain: null };
if (KEY) $("back").href = "index.html?k=" + encodeURIComponent(KEY);
if (ONLINE) $("back").style.display = "none";

function api(path, opt) {
  return fetch(BASE + "/api/share/" + path + (path.includes("?") ? "&" : "?") + AUTH, opt);
}

// ---------------------------------------------------------- 登入（Mac／手機／線上版從外面連進來時）
function showBox(html) {
  $("emptyMsg").innerHTML = html;
  $("empty").style.display = "";
  $("v").removeAttribute("src");
}

function askServer(msg) {
  S.blocked = true;
  showBox(`<div class="box"><b>連線到管理伺服器</b>
    <div class="note">${msg || "請輸入管理伺服器的「外出觀看網址」（在伺服器電腦的 VR 畫面分享頁按「開啟外出觀看網址」取得）。"}</div>
    <input id="lgS" placeholder="https://xxxx.trycloudflare.com" value="${BASE}" autocomplete="off" spellcheck="false">
    <button id="lgGo" class="on">連線</button></div>`);
  $("lgGo").onclick = () => {
    const u = $("lgS").value.trim();
    if (!/^https?:\/\//.test(u)) return alert("網址要以 https:// 開頭");
    location.href = location.pathname + "?s=" + encodeURIComponent(u);
  };
}

function askLogin(msg) {
  S.blocked = true;
  showBox(`<div class="box"><b>登入管理伺服器</b>
    <div class="note">${msg || "請用有「成績報表」或「帳號管理」權限的帳號登入（老師、管理員）。"}</div>
    <input id="lgU" placeholder="帳號" autocomplete="username" spellcheck="false">
    <input id="lgP" class="pw" placeholder="網頁密碼" autocomplete="off" spellcheck="false">
    <button id="lgGo" class="on">登入</button>
    ${ONLINE ? '<a href="#" id="lgChg">換一台伺服器</a>' : ""}</div>`);
  const go = async () => {
    try {
      const r = await fetch(BASE + "/api/login", { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ uid: $("lgU").value.trim(), pw: $("lgP").value }) });
      const j = await r.json();
      if (!r.ok) return alert(j.error || "登入失敗");
      TOKEN = j.token;
      localStorage.setItem(TKEY, TOKEN);
      AUTH = "t=" + encodeURIComponent(TOKEN);
      S.blocked = false;
      $("who").textContent = (j.user && j.user.name) || "";
      $("bOut").style.display = "";
      refresh();
      tunnelPanel();
    } catch (e) {
      alert("連不到管理伺服器：" + e.message);
    }
  };
  $("lgGo").onclick = go;
  $("lgP").onkeydown = (e) => e.key === "Enter" && go();
  if ($("lgChg")) $("lgChg").onclick = (e) => { e.preventDefault(); askServer(); };
}

$("bOut").onclick = () => {
  if (BASE || TOKEN) fetch(BASE + "/api/logout?" + AUTH, { method: "POST" }).catch(() => {});
  localStorage.removeItem(TKEY);
  TOKEN = ""; AUTH = "t=";
  $("bOut").style.display = "none";
  $("who").textContent = "";
  $("tun").style.display = "none";
  askLogin();
};
if (TOKEN && !KEY) $("bOut").style.display = "";

// ---------------------------------------------------------- 外出觀看網址（Cloudflare 通道）
async function tunnelPanel() {
  let j;
  try {
    const r = await fetch(BASE + "/api/admin/tunnel?" + AUTH);
    if (!r.ok) { $("tun").style.display = "none"; return; }
    j = await r.json();
  } catch (e) { return; }
  $("tun").style.display = "";
  const st = j.state;
  $("tunBtn").textContent = st === "on" ? "關閉外出觀看網址" : st === "starting" ? "開啟中…" : "開啟外出觀看網址";
  $("tunBtn").disabled = st === "starting";
  $("tunBtn").classList.toggle("on", st !== "on");
  let html = "";
  if (st === "on") {
    html = `<div>Mac、iPhone、iPad、Android 或其他地方的電腦，用瀏覽器開這個網址就能看（要用老師或管理員帳號登入）：</div>
      <div class="url"><a href="${j.share_url}" target="_blank">${j.share_url}</a> <button id="tunCopy">複製</button></div>
      <img class="qr" src="${BASE}/api/admin/tunnel/qr.svg?${AUTH}&_=${encodeURIComponent(j.url)}" alt="QR 碼">
      <div class="note">手機掃 QR 碼即可開啟。網址每次開啟都會不同；關掉伺服器或按「關閉」後就失效。</div>`;
  } else if (st === "starting") {
    html = `<div>正在建立 Cloudflare 加密通道${j.progress > 0 && j.progress < 1 ? "（第一次使用，下載通道程式 " + Math.round(j.progress * 100) + "%）" : ""}…</div>`;
  } else if (st === "error") {
    html = `<div style="color:var(--warn)">開啟失敗：${j.error}</div>`;
  } else {
    html = `<div class="note">目前只有同一個區域網路（同一台 Wi-Fi 分享器）的電腦可以看。要讓 Mac、手機或外地的老師觀看，請按「開啟外出觀看網址」（使用 Cloudflare 免費加密通道，網址是 https，手機也能對 VR 說話）。</div>`;
  }
  const sig = st + "|" + j.url + "|" + j.error + "|" + Math.round(j.progress * 20);
  if (sig !== S.tunSig) { S.tunSig = sig; $("tunBody").innerHTML = html; }   // 沒變就不重畫（QR 碼不會一直閃）
  if ($("tunCopy")) $("tunCopy").onclick = () => navigator.clipboard.writeText(j.share_url).then(() => { $("tunCopy").textContent = "已複製"; });
  clearTimeout(S.tunT);
  S.tunT = setTimeout(tunnelPanel, st === "starting" ? 1000 : 8000);
}
$("tunBtn").onclick = async () => {
  const on = $("tunBtn").textContent.startsWith("關閉");
  if (on && !confirm("關閉後，外面的人就看不到了。確定關閉？")) return;
  $("tunBtn").disabled = true;
  try {
    const r = await fetch(BASE + "/api/admin/tunnel?" + AUTH, { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: on ? "stop" : "start" }) });
    const j = await r.json();
    if (!r.ok) alert(j.error || "操作失敗");
  } catch (e) {}
  tunnelPanel();
};

// ---------------------------------------------------------- 裝置清單
async function refresh() {
  try {
    if (S.blocked) return;
    if (ONLINE && !BASE) return askServer();
    if (!KEY && !TOKEN) return askLogin();
    const r = await api("list");
    if (r.status === 401) {
      const had = !!TOKEN;
      localStorage.removeItem(TKEY);
      TOKEN = "";
      if (KEY) return showBox("管理視窗的連線金鑰已失效，請關閉後重新開啟「VR 畫面分享」。");
      return askLogin(had ? "登入已過期，或這個帳號沒有觀看 VR 畫面的權限（需要「成績報表」或「帳號管理」權限）。" : "");
    }
    const j = await r.json();
    S.list = j.data || [];
  } catch (e) {
    S.list = [];
  }
  const sel = $("dev");
  const cur = S.dev;
  sel.innerHTML = "";
  if (!S.list.length) sel.innerHTML = '<option value="">（等待 VR 頭盔開始分享…）</option>';
  for (const d of S.list) {
    const o = document.createElement("option");
    o.value = d.dev;
    o.textContent = (d.name || "VR 頭盔") + (d.user ? "－" + d.user : "") + "（" + d.watchers + " 人觀看）";
    sel.appendChild(o);
  }
  const still = S.list.find((d) => d.dev === cur);
  if (still) sel.value = cur;
  else if (S.list.length) choose(S.list[0].dev);
  else choose("");
  const d = S.list.find((x) => x.dev === S.dev);
  $("badge").textContent = d ? "● 直播中　" + (d.name || "VR 頭盔") + (d.user ? "－" + d.user : "") : "";
  $("badge").style.display = d ? "" : "none";
}

function choose(dev) {
  if (dev === S.dev) return;
  S.dev = dev;
  S.aseq = 0;
  const v = $("v");
  if (dev) {
    if (BASE) v.crossOrigin = "anonymous";          // 線上版：錄影要把畫面畫到 canvas
    v.src = BASE + "/api/share/stream?d=" + encodeURIComponent(dev) + "&" + AUTH + "&_=" + Date.now();
    $("empty").style.display = "none";
  } else {
    v.removeAttribute("src");
    $("empty").style.display = "";
  }
}
$("dev").onchange = (e) => choose(e.target.value);
$("v").onerror = () => setTimeout(() => { const d = S.dev; S.dev = ""; choose(d); }, 1500);

// ---------------------------------------------------------- 聲音
function audioCtx() {
  if (!S.ctx) {
    S.ctx = new (window.AudioContext || window.webkitAudioContext)();
    S.vrGain = S.ctx.createGain();
    S.vrGain.connect(S.ctx.destination);
    S.recDest = S.ctx.createMediaStreamDestination();
    S.vrGain.connect(S.recDest);
  }
  if (S.ctx.state === "suspended") S.ctx.resume();
  return S.ctx;
}

async function listenLoop() {
  while (S.listen) {
    if (!S.dev) { await sleep(500); continue; }
    try {
      const r = await api("audio?d=" + encodeURIComponent(S.dev) + "&since=" + S.aseq);
      S.aseq = parseInt(r.headers.get("X-Seq") || "0", 10);
      const buf = await r.arrayBuffer();
      if (buf.byteLength >= 2) playPcm(new Int16Array(buf.slice(0, buf.byteLength - (buf.byteLength % 2))));
    } catch (e) {
      await sleep(800);
    }
  }
}

function playPcm(pcm) {
  const ctx = audioCtx();
  const ab = ctx.createBuffer(1, pcm.length, RATE);
  const ch = ab.getChannelData(0);
  for (let i = 0; i < pcm.length; i++) ch[i] = pcm[i] / 32768;
  const src = ctx.createBufferSource();
  src.buffer = ab;
  src.connect(S.vrGain);
  const now = ctx.currentTime;
  if (S.playAt < now + 0.05 || S.playAt > now + 1.2) S.playAt = now + 0.15;   // 太慢或累積太多 → 重新對齊
  src.start(S.playAt);
  S.playAt += ab.duration;
}

$("bListen").onclick = () => {
  S.listen = !S.listen;
  $("bListen").classList.toggle("on", S.listen);
  $("bListen").textContent = S.listen ? "🔊 正在聽 VR 聲音" : "🔈 聽 VR 聲音";
  if (S.listen) { audioCtx(); listenLoop(); }
};

async function startTalk() {
  const ctx = audioCtx();
  try {
    S.mic = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } });
  } catch (e) {
    alert("無法使用麥克風：" + e.message + "\n\n其他電腦或手機用瀏覽器開啟時，需在本機（localhost）或 https 才能使用麥克風。");
    return false;
  }
  S.micSrc = ctx.createMediaStreamSource(S.mic);
  S.micGain = ctx.createGain();
  S.micSrc.connect(S.micGain);
  S.micGain.connect(S.recDest);
  S.proc = ctx.createScriptProcessor(4096, 1, 1);
  const ratio = ctx.sampleRate / RATE;
  S.proc.onaudioprocess = (ev) => {
    const x = ev.inputBuffer.getChannelData(0);
    let peak = 0;
    for (let i = 0; i < x.length; i++) peak = Math.max(peak, Math.abs(x[i]));
    $("meter").firstElementChild.style.width = Math.min(100, peak * 140) + "%";
    for (let i = 0; i < x.length; i += ratio) {
      const s = Math.max(-1, Math.min(1, x[Math.floor(i)]));
      S.talkBuf.push(s * 32767);
    }
    if (S.talkBuf.length >= RATE * 0.25) flushTalk();
  };
  S.micSrc.connect(S.proc);
  const mute = ctx.createGain(); mute.gain.value = 0;
  S.proc.connect(mute); mute.connect(ctx.destination);
  return true;
}

function flushTalk() {
  if (!S.dev || !S.talkBuf.length) { S.talkBuf = []; return; }
  const pcm = Int16Array.from(S.talkBuf);
  S.talkBuf = [];
  api("talk?d=" + encodeURIComponent(S.dev), { method: "POST", body: pcm.buffer, headers: { "Content-Type": "application/octet-stream" } }).catch(() => {});
}

function stopTalk() {
  if (S.proc) { S.proc.disconnect(); S.proc = null; }
  if (S.micSrc) { S.micSrc.disconnect(); S.micSrc = null; }
  if (S.mic) { S.mic.getTracks().forEach((t) => t.stop()); S.mic = null; }
  $("meter").firstElementChild.style.width = "0";
  flushTalk();
}

$("bTalk").onclick = async () => {
  if (!S.talk) {
    if (!(await startTalk())) return;
    S.talk = true;
  } else {
    stopTalk();
    S.talk = false;
  }
  $("bTalk").classList.toggle("on", S.talk);
  $("bTalk").textContent = S.talk ? "🎙️ 說話中（再按一下停止）" : "🎙️ 對 VR 說話";
};

// ---------------------------------------------------------- 錄影、截圖
function frameCanvas() {
  const v = $("v");
  const c = S.canvas || (S.canvas = document.createElement("canvas"));
  c.width = v.naturalWidth || 1280;
  c.height = v.naturalHeight || 720;
  return c;
}

function stamp() {
  const d = new Date(), z = (n) => String(n).padStart(2, "0");
  return d.getFullYear() + z(d.getMonth() + 1) + z(d.getDate()) + "_" + z(d.getHours()) + z(d.getMinutes()) + z(d.getSeconds());
}

function save(blob, name) {
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = name;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
}

$("bShot").onclick = () => {
  if (!S.dev) return alert("目前沒有畫面可以截圖。");
  const c = frameCanvas();
  c.getContext("2d").drawImage($("v"), 0, 0, c.width, c.height);
  c.toBlob((b) => save(b, "VR截圖_" + stamp() + ".png"), "image/png");
};

$("bRec").onclick = () => {
  if (S.rec) { S.rec.stop(); return; }
  if (!S.dev) return alert("目前沒有畫面可以錄影。");
  audioCtx();
  if (!S.listen) $("bListen").click();          // 錄影時一併錄 VR 聲音
  const c = frameCanvas();
  const g = c.getContext("2d");
  S.drawTimer = setInterval(() => { try { g.drawImage($("v"), 0, 0, c.width, c.height); } catch (e) {} }, 1000 / 30);
  const stream = new MediaStream([...c.captureStream(30).getVideoTracks(), ...S.recDest.stream.getAudioTracks()]);
  const types = ["video/webm;codecs=vp9,opus", "video/webm;codecs=vp8,opus", "video/webm", "video/mp4;codecs=avc1,mp4a.40.2", "video/mp4"];
  const mime = types.find((t) => window.MediaRecorder && MediaRecorder.isTypeSupported(t)) || "";
  S.recChunks = [];
  S.rec = new MediaRecorder(stream, mime ? { mimeType: mime, videoBitsPerSecond: 4000000 } : {});
  S.rec.ondataavailable = (e) => { if (e.data.size) S.recChunks.push(e.data); };
  S.rec.onstop = () => {
    clearInterval(S.drawTimer);
    const mp4 = (S.rec.mimeType || mime).startsWith("video/mp4");     // iPhone／iPad／Mac Safari 錄成 MP4
    save(new Blob(S.recChunks, { type: mp4 ? "video/mp4" : "video/webm" }), "VR錄影_" + stamp() + (mp4 ? ".mp4" : ".webm"));
    S.rec = null;
    $("bRec").classList.remove("rec");
    $("bRec").textContent = "⏺ 開始錄影";
    $("recbadge").style.display = "none";
  };
  S.rec.start(1000);
  S.recT0 = Date.now();
  $("bRec").classList.add("rec");
  $("bRec").textContent = "⏹ 停止並存檔";
  $("recbadge").style.display = "block";
};

setInterval(() => {
  if (!S.rec) return;
  const s = Math.floor((Date.now() - S.recT0) / 1000);
  $("rect").textContent = String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0");
}, 500);

$("bFull").onclick = () => {
  const st = $("stage");
  if (document.fullscreenElement) return document.exitFullscreen();
  if (st.classList.contains("full")) return st.classList.remove("full");
  if (st.requestFullscreen) st.requestFullscreen().catch(() => st.classList.add("full"));
  else st.classList.add("full");                  // iPhone 不支援元素全螢幕 → 鋪滿視窗
};

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
refresh();
setInterval(refresh, 2500);
tunnelPanel();
if ("serviceWorker" in navigator && ONLINE) navigator.serviceWorker.register("sw.js").catch(() => {});

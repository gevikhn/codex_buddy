local Web = {}

local JSON = rawget(_G, "sjson") or rawget(_G, "json")

local function text_or(value, fallback)
  if value == nil then
    return fallback or ""
  end
  local text = tostring(value)
  if text == "" then
    return fallback or ""
  end
  return text
end

local function trim(text)
  return tostring(text or ""):match("^%s*(.-)%s*$") or ""
end

local function url_decode(text)
  text = tostring(text or "")
  text = text:gsub("+", " ")
  text = text:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  return text
end

local function parse_query(query)
  local out = {}
  for pair in tostring(query or ""):gmatch("([^&]+)") do
    local key, value = pair:match("^([^=]*)=(.*)$")
    if not key then
      key = pair
      value = ""
    end
    out[url_decode(key)] = url_decode(value)
  end
  return out
end

local function bool_value(value, fallback)
  if type(value) == "boolean" then
    return value
  end
  local text = tostring(value or ""):lower()
  if text == "1" or text == "true" or text == "yes" or text == "on" then
    return true
  end
  if text == "0" or text == "false" or text == "no" or text == "off" then
    return false
  end
  return fallback
end

local function number_value(value, fallback, low, high)
  local n = tonumber(value)
  if n == nil then
    n = fallback
  end
  n = tonumber(n) or 0
  if low ~= nil and n < low then n = low end
  if high ~= nil and n > high then n = high end
  return math.floor(n)
end

local function now_ms()
  if millis then
    local ok, value = pcall(millis)
    if ok and type(value) == "number" then
      return value
    end
  end
  if tmr and tmr.now then
    local ok, value = pcall(function() return tmr.now() end)
    if ok and type(value) == "number" then
      return math.floor(value / 1000)
    end
  end
  return 0
end

local function get_brightness()
  if not sys or not sys.getbrightness then
    return nil
  end
  local ok, value = pcall(function()
    return sys.getbrightness()
  end)
  if ok and type(value) == "number" then
    return number_value(value, 0, 0, 100)
  end
  return nil
end

local function json_escape(text)
  text = tostring(text or "")
  text = text:gsub("\\", "\\\\")
  text = text:gsub("\"", "\\\"")
  text = text:gsub("\r", "\\r")
  text = text:gsub("\n", "\\n")
  return text
end

local function encode_json(value)
  if JSON and JSON.encode then
    local ok, raw = pcall(JSON.encode, value)
    if ok and raw then
      return raw
    end
  end

  if value.status then
    local st = value.status
    return string.format(
      '{"ok":%s,"status":{"online":%s,"pet_state":"%s","last_error":"%s","sleep_enabled":%s,"sleep_allowed":%s,"sleep_profile":"%s","running_or_busy":%s,"dimmed":%s,"idle_age_seconds":%d,"sleep_after_seconds":%d,"due_in_seconds":%d,"sleep_brightness":%d,"current_brightness":%s,"normal_brightness":%s,"last_activity_signature_len":%d},"error":"%s","message":"%s"}',
      value.ok == false and "false" or "true",
      st.online and "true" or "false",
      json_escape(st.pet_state),
      json_escape(st.last_error),
      st.sleep_enabled and "true" or "false",
      st.sleep_allowed ~= false and "true" or "false",
      json_escape(st.sleep_profile),
      st.running_or_busy and "true" or "false",
      st.dimmed and "true" or "false",
      number_value(st.idle_age_seconds, 0, 0, 86400),
      number_value(st.sleep_after_seconds, 180, 10, 86400),
      number_value(st.due_in_seconds, 0, 0, 86400),
      number_value(st.sleep_brightness, 15, 0, 100),
      st.current_brightness == nil and "null" or tostring(number_value(st.current_brightness, 0, 0, 100)),
      st.normal_brightness == nil and "null" or tostring(number_value(st.normal_brightness, 0, 0, 100)),
      number_value(st.last_activity_signature_len, 0, 0, 100000),
      json_escape(value.error),
      json_escape(value.message)
    )
  end

  local config = value.config or value
  return string.format(
    '{"ok":%s,"config":{"bridge_url":"%s","character":"%s","use_gif":%s,"background_rgba":"%s","sleep_enabled":%s,"sleep_while_running":%s,"sleep_after_seconds":%d,"sleep_brightness":%d,"running_sleep_after_seconds":%d,"running_sleep_brightness":%d},"error":"%s","message":"%s"}',
    value.ok == false and "false" or "true",
    json_escape(config.bridge_url),
    json_escape(config.character),
    config.use_gif == false and "false" or "true",
    json_escape(config.background_rgba or "rgba(0,0,0,1)"),
    config.sleep_enabled == false and "false" or "true",
    config.sleep_while_running == false and "false" or "true",
    number_value(config.sleep_after_seconds, 180, 10, 86400),
    number_value(config.sleep_brightness, 15, 0, 100),
    number_value(config.running_sleep_after_seconds, 600, 10, 86400),
    number_value(config.running_sleep_brightness, 8, 0, 100),
    json_escape(value.error),
    json_escape(value.message)
  )
end

local function response(status, content_type, body, headers)
  local h = {
    ["cache-control"] = "no-store",
    ["connection"] = "close",
  }
  for k, v in pairs(headers or {}) do
    h[k] = v
  end
  return {
    status = status or "200 OK",
    type = content_type or "text/plain; charset=utf-8",
    headers = h,
    body = body or "",
  }
end

local function json_response(status, value)
  return response(status, "application/json; charset=utf-8", encode_json(value), {
    ["access-control-allow-origin"] = "*",
  })
end

local function js_string(text)
  text = tostring(text or "")
  text = text:gsub("\\", "\\\\")
  text = text:gsub("\"", "\\\"")
  return text
end

local function html_escape(text)
  text = tostring(text or "")
  text = text:gsub("&", "&amp;")
  text = text:gsub("<", "&lt;")
  text = text:gsub(">", "&gt;")
  text = text:gsub("\"", "&quot;")
  return text
end

local function read_config(path)
  if not file or not file.getcontents then
    return {}
  end
  local raw = file.getcontents(path)
  if not raw or raw == "" then
    return {}
  end
  if JSON and JSON.decode then
    local ok, doc = pcall(function()
      return JSON.decode(raw)
    end)
    if ok and type(doc) == "table" then
      return doc
    end
  end
  return {}
end

local function write_config(path, config)
  local raw = nil
  if JSON and JSON.encode then
    local ok, encoded = pcall(JSON.encode, config)
    if ok and encoded then
      raw = encoded
    end
  end
  if not raw then
    raw = string.format(
      '{"bridge_url":"%s","character":"%s","use_gif":%s,"background_rgba":"%s","sleep_enabled":%s,"sleep_while_running":%s,"sleep_after_seconds":%d,"sleep_brightness":%d,"running_sleep_after_seconds":%d,"running_sleep_brightness":%d}',
      json_escape(config.bridge_url),
      json_escape(config.character),
      config.use_gif == false and "false" or "true",
      json_escape(config.background_rgba or "rgba(0,0,0,1)"),
      config.sleep_enabled == false and "false" or "true",
      config.sleep_while_running == false and "false" or "true",
      number_value(config.sleep_after_seconds, 180, 10, 86400),
      number_value(config.sleep_brightness, 15, 0, 100),
      number_value(config.running_sleep_after_seconds, 600, 10, 86400),
      number_value(config.running_sleep_brightness, 8, 0, 100)
    )
  end

  if file and file.putcontents then
    local ok, ret = pcall(function()
      return file.putcontents(path, raw)
    end)
    if ok and ret ~= false then
      return true
    end
    return false, tostring(ret)
  end

  if file and file.open then
    local ok = pcall(function()
      file.open(path, "w+")
      file.write(raw)
      file.close()
    end)
    return ok, ok and nil or "write failed"
  end

  return false, "file api missing"
end

local function build_html(api_prefix)
  api_prefix = js_string(api_prefix)
  return table.concat({
[=[<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Codex Buddy 配置</title>
<style>
:root{color-scheme:light;--bg:#f4f7fb;--panel:#fff;--panel2:#f9fbff;--line:#dbe3ef;--text:#152033;--muted:#667085;--blue:#1476c8;--green:#188a5c;--red:#d92d20;--shadow:0 16px 40px rgba(32,48,72,.08);--radius:8px}
*{box-sizing:border-box}
html,body{min-height:100%}
body{margin:0;background:linear-gradient(180deg,#fff 0%,var(--bg) 100%);color:var(--text);font:15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif}
button,input,select{font:inherit;color:inherit}
.page{width:min(860px,calc(100% - 32px));margin:0 auto;padding:24px 0 32px}
.top{display:flex;align-items:flex-end;justify-content:space-between;gap:16px;margin-bottom:14px}
h1{margin:0;font-size:28px;line-height:1.1;letter-spacing:0}
.summary{margin:6px 0 0;color:var(--muted)}
.main-link{min-height:40px;display:inline-flex;align-items:center;justify-content:center;padding:0 14px;border:1px solid var(--line);border-radius:var(--radius);background:#fff;color:var(--text);text-decoration:none}
.panel{padding:16px;border:1px solid var(--line);border-radius:var(--radius);background:linear-gradient(135deg,var(--panel),var(--panel2));box-shadow:var(--shadow)}
.form{display:grid;gap:14px}
.grid2{display:grid;grid-template-columns:1fr 160px;gap:10px}
.advanced{border-top:1px solid var(--line);padding-top:4px}
.advanced summary{min-height:44px;display:flex;align-items:center;justify-content:space-between;cursor:pointer;color:var(--text);font-weight:800;list-style:none}
.advanced summary::-webkit-details-marker{display:none}
.advanced summary:after{content:"+";width:24px;height:24px;display:inline-flex;align-items:center;justify-content:center;border:1px solid var(--line);border-radius:50%;color:var(--muted);font-weight:700}
.advanced[open] summary:after{content:"-"}
.advanced-body{display:grid;gap:14px;padding-top:8px}
label{display:block;margin-bottom:6px;color:var(--muted);font-size:13px;font-weight:700}
input,select{width:100%;min-height:44px;border:1px solid var(--line);border-radius:var(--radius);background:#fff;padding:0 11px;outline:none}
input:focus,select:focus,button:focus-visible{border-color:rgba(20,118,200,.55);box-shadow:0 0 0 4px rgba(20,118,200,.14)}
.switch{display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:48px;padding:0 12px;border:1px solid var(--line);border-radius:var(--radius);background:#fff}
.switch span{color:var(--muted);font-size:13px}
.switch input{width:22px;height:22px;min-height:22px}
.actions{display:flex;flex-wrap:wrap;gap:8px;align-items:center}
button{min-height:44px;border:1px solid var(--line);border-radius:var(--radius);background:#fff;padding:0 14px;cursor:pointer;touch-action:manipulation}
.primary{border-color:transparent;background:linear-gradient(135deg,#1476c8,#46a3e8);color:#fff;font-weight:800;box-shadow:0 10px 22px rgba(20,118,200,.2)}
.status{min-height:24px;color:var(--muted);font-size:13px}
.status.ok{color:var(--green)}.status.error{color:var(--red)}
.status-grid{display:grid;grid-template-columns:repeat(4,1fr);gap:8px;margin-top:14px}
.metric{min-height:58px;padding:9px 10px;border:1px solid var(--line);border-radius:var(--radius);background:#fff}
.metric span{display:block;color:var(--muted);font-size:12px;font-weight:700}
.metric strong{display:block;margin-top:3px;font-size:18px;line-height:1.1}
.note{margin:14px 0 0;padding:10px;border-left:3px solid var(--blue);border-radius:var(--radius);background:#eef6ff;color:#385c7e;font-size:13px}
.code{display:block;margin-top:6px;padding:8px 10px;border-radius:var(--radius);background:#111827;color:#e5eefb;font:12px/1.45 ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace;overflow-wrap:anywhere}
.footer{margin-top:14px;color:#8a94a6;font-size:12px;text-align:center}
@media(max-width:640px){.page{width:min(100% - 20px,860px);padding-top:14px}.top{align-items:flex-start}.grid2,.status-grid{grid-template-columns:1fr 1fr}h1{font-size:24px}}
</style>
</head>
<body>
<main class="page">
  <header class="top">
    <div>
      <h1>Codex Buddy 配置</h1>
      <p class="summary">调整设备端连接的电脑 bridge、角色显示和空闲休眠。</p>
    </div>
    <a class="main-link" href="/main">返回主界面</a>
  </header>

  <section class="panel">
    <form class="form" id="configForm">
      <div>
        <label for="bridgeInput">Bridge URL</label>
        <input id="bridgeInput" name="bridge_url" autocomplete="off" placeholder="http://192.168.0.80:8788" required>
      </div>

      <div class="grid2">
        <div>
          <label for="characterInput">角色目录</label>
          <input id="characterInput" name="character" autocomplete="off" placeholder="bufo">
        </div>
        <div>
          <label for="gifSelect">动画</label>
          <select id="gifSelect" name="use_gif">
            <option value="true">使用 GIF</option>
            <option value="false">使用 Canvas</option>
          </select>
        </div>
      </div>

      <label class="switch">
        <span>启用 GIF 角色资源</span>
        <input id="gifToggle" type="checkbox" checked>
      </label>

      <label class="switch">
        <span>空闲后降低屏幕亮度</span>
        <input id="sleepToggle" type="checkbox" checked>
      </label>

      <label class="switch">
        <span>Running/Busy 时允许休眠</span>
        <input id="runningSleepToggle" type="checkbox" checked>
      </label>

      <div class="grid2">
        <div>
          <label for="sleepAfterInput">普通休眠时长（秒）</label>
          <input id="sleepAfterInput" name="sleep_after_seconds" type="number" min="10" max="86400" step="10" inputmode="numeric">
        </div>
        <div>
          <label for="sleepBrightnessInput">普通休眠亮度</label>
          <input id="sleepBrightnessInput" name="sleep_brightness" type="number" min="0" max="100" step="1" inputmode="numeric">
        </div>
      </div>

      <div class="grid2">
        <div>
          <label for="runningSleepAfterInput">Running 休眠时长（秒）</label>
          <input id="runningSleepAfterInput" name="running_sleep_after_seconds" type="number" min="10" max="86400" step="10" inputmode="numeric">
        </div>
        <div>
          <label for="runningSleepBrightnessInput">Running 休眠亮度</label>
          <input id="runningSleepBrightnessInput" name="running_sleep_brightness" type="number" min="0" max="100" step="1" inputmode="numeric">
        </div>
      </div>

      <details class="advanced">
        <summary>高级显示设置</summary>
        <div class="advanced-body">
          <div class="grid2">
            <div>
              <label for="backgroundInput">背景颜色（RGBA）</label>
              <input id="backgroundInput" name="background_rgba" autocomplete="off" placeholder="rgba(0,0,0,1)">
            </div>
            <div>
              <label for="backgroundColorInput">调色板</label>
              <input id="backgroundColorInput" type="color" value="#000000">
            </div>
          </div>

          <div>
            <label for="backgroundAlphaInput">背景透明度</label>
            <input id="backgroundAlphaInput" type="number" min="0" max="1" step="0.05" inputmode="decimal">
          </div>
        </div>
      </details>

      <div class="actions">
        <button class="primary" type="submit">保存并应用</button>
        <button type="button" id="reloadButton">重新读取</button>
      </div>
      <div class="status" id="statusLine" role="status" aria-live="polite">正在读取配置...</div>
    </form>

    <p class="note">保存后设备会立即使用新配置。Bridge 服务仍需在电脑端运行，例如：<code class="code">python src/bridge_server.py --host 0.0.0.0 --port 8788</code></p>
  </section>

  <section class="panel" style="margin-top:14px">
    <div class="status-grid">
      <div class="metric"><span>休眠状态</span><strong id="dimmedValue">--</strong></div>
      <div class="metric"><span>空闲时间</span><strong id="idleAgeValue">--</strong></div>
      <div class="metric"><span>距触发</span><strong id="dueInValue">--</strong></div>
      <div class="metric"><span>当前亮度</span><strong id="brightnessValue">--</strong></div>
      <div class="metric"><span>休眠亮度</span><strong id="sleepBrightnessValue">--</strong></div>
      <div class="metric"><span>休眠 Profile</span><strong id="sleepProfileValue">--</strong></div>
      <div class="metric"><span>Running/Busy</span><strong id="runningValue">--</strong></div>
      <div class="metric"><span>签名长度</span><strong id="signatureValue">--</strong></div>
    </div>
    <div class="status" id="runtimeStatusLine" role="status" aria-live="polite">正在读取运行状态...</div>
  </section>
  <div class="footer">Open source license: GPL-3.0 · github.com/clocteck</div>
</main>

<script>
const API = "]=], api_prefix, [=[";
const bridgeInput = document.getElementById("bridgeInput");
const characterInput = document.getElementById("characterInput");
const gifSelect = document.getElementById("gifSelect");
const gifToggle = document.getElementById("gifToggle");
const backgroundInput = document.getElementById("backgroundInput");
const backgroundColorInput = document.getElementById("backgroundColorInput");
const backgroundAlphaInput = document.getElementById("backgroundAlphaInput");
const sleepToggle = document.getElementById("sleepToggle");
const runningSleepToggle = document.getElementById("runningSleepToggle");
const sleepAfterInput = document.getElementById("sleepAfterInput");
const sleepBrightnessInput = document.getElementById("sleepBrightnessInput");
const runningSleepAfterInput = document.getElementById("runningSleepAfterInput");
const runningSleepBrightnessInput = document.getElementById("runningSleepBrightnessInput");
const statusLine = document.getElementById("statusLine");
const runtimeStatusLine = document.getElementById("runtimeStatusLine");

function setStatus(text, tone){
  statusLine.textContent = text || "";
  statusLine.className = "status " + (tone || "");
}

function setRuntimeStatus(text, tone){
  runtimeStatusLine.textContent = text || "";
  runtimeStatusLine.className = "status " + (tone || "");
}

function setText(id, text){
  const node = document.getElementById(id);
  if(node) node.textContent = text;
}

function fmtSeconds(value){
  const n = Number(value);
  if(!Number.isFinite(n)) return "--";
  return Math.max(0, Math.floor(n)) + "s";
}

function syncGifFromSelect(){
  gifToggle.checked = gifSelect.value !== "false";
}

function syncGifFromToggle(){
  gifSelect.value = gifToggle.checked ? "true" : "false";
}

function clampNumber(value, min, max, fallback){
  const n = Number(value);
  if(!Number.isFinite(n)) return fallback;
  return Math.max(min, Math.min(max, n));
}

function rgbToHex(r, g, b){
  return "#" + [r,g,b].map((v) => Math.max(0, Math.min(255, Number(v) || 0)).toString(16).padStart(2, "0")).join("");
}

function hexToRgb(hex){
  const clean = String(hex || "").replace("#", "");
  if(!/^[0-9a-fA-F]{6}$/.test(clean)) return {r:0,g:0,b:0};
  return {
    r: parseInt(clean.slice(0,2), 16),
    g: parseInt(clean.slice(2,4), 16),
    b: parseInt(clean.slice(4,6), 16)
  };
}

function parseRgba(text){
  const match = String(text || "").match(/^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([0-9.]+))?\s*\)$/i);
  if(!match) return {r:0,g:0,b:0,a:1};
  let a = match[4] == null ? 1 : Number(match[4]);
  if(Number.isFinite(a) && a > 1 && a <= 100) a = a / 100;
  return {
    r: Math.max(0, Math.min(255, Number(match[1]) || 0)),
    g: Math.max(0, Math.min(255, Number(match[2]) || 0)),
    b: Math.max(0, Math.min(255, Number(match[3]) || 0)),
    a: clampNumber(a, 0, 1, 1)
  };
}

function formatRgba(r, g, b, a){
  const alpha = clampNumber(a, 0, 1, 1);
  const alphaText = String(Math.round(alpha * 100) / 100);
  return "rgba(" + Math.round(r) + "," + Math.round(g) + "," + Math.round(b) + "," + alphaText + ")";
}

function syncBackgroundFromText(){
  const rgba = parseRgba(backgroundInput.value || "rgba(0,0,0,1)");
  backgroundColorInput.value = rgbToHex(rgba.r, rgba.g, rgba.b);
  backgroundAlphaInput.value = String(rgba.a);
}

function syncBackgroundFromPicker(){
  const rgb = hexToRgb(backgroundColorInput.value);
  const alpha = clampNumber(backgroundAlphaInput.value, 0, 1, 1);
  backgroundInput.value = formatRgba(rgb.r, rgb.g, rgb.b, alpha);
}

async function loadConfig(){
  const res = await fetch(API + "/config?_=" + Date.now(), {cache:"no-store"});
  if(!res.ok) throw new Error("HTTP " + res.status);
  const data = await res.json();
  const cfg = data.config || {};
  bridgeInput.value = cfg.bridge_url || "";
  characterInput.value = cfg.character || "bufo";
  gifSelect.value = cfg.use_gif === false ? "false" : "true";
  backgroundInput.value = cfg.background_rgba || "rgba(0,0,0,1)";
  syncBackgroundFromText();
  sleepToggle.checked = cfg.sleep_enabled !== false;
  runningSleepToggle.checked = cfg.sleep_while_running !== false;
  sleepAfterInput.value = String(cfg.sleep_after_seconds || 180);
  sleepBrightnessInput.value = String(cfg.sleep_brightness == null ? 15 : cfg.sleep_brightness);
  runningSleepAfterInput.value = String(cfg.running_sleep_after_seconds || 600);
  runningSleepBrightnessInput.value = String(cfg.running_sleep_brightness == null ? 8 : cfg.running_sleep_brightness);
  syncGifFromSelect();
  setStatus("当前配置已载入。", "ok");
}

async function saveConfig(ev){
  ev.preventDefault();
  syncGifFromToggle();
  setStatus("正在保存...", "");
  const params = new URLSearchParams({
    bridge_url: bridgeInput.value.trim(),
    character: characterInput.value.trim() || "bufo",
    use_gif: gifSelect.value,
    background_rgba: backgroundInput.value.trim() || "rgba(0,0,0,1)",
    sleep_enabled: sleepToggle.checked ? "true" : "false",
    sleep_while_running: runningSleepToggle.checked ? "true" : "false",
    sleep_after_seconds: sleepAfterInput.value || "180",
    sleep_brightness: sleepBrightnessInput.value || "15",
    running_sleep_after_seconds: runningSleepAfterInput.value || "600",
    running_sleep_brightness: runningSleepBrightnessInput.value || "8"
  });
  const res = await fetch(API + "/save?" + params.toString(), {cache:"no-store"});
  const data = await res.json();
  if(!res.ok || !data.ok){
    throw new Error(data.error || data.message || "保存失败");
  }
  const cfg = data.config || {};
  bridgeInput.value = cfg.bridge_url || bridgeInput.value;
  characterInput.value = cfg.character || characterInput.value;
  gifSelect.value = cfg.use_gif === false ? "false" : "true";
  backgroundInput.value = cfg.background_rgba || backgroundInput.value || "rgba(0,0,0,1)";
  syncBackgroundFromText();
  sleepToggle.checked = cfg.sleep_enabled !== false;
  runningSleepToggle.checked = cfg.sleep_while_running !== false;
  sleepAfterInput.value = String(cfg.sleep_after_seconds || sleepAfterInput.value || 180);
  sleepBrightnessInput.value = String(cfg.sleep_brightness == null ? (sleepBrightnessInput.value || 15) : cfg.sleep_brightness);
  runningSleepAfterInput.value = String(cfg.running_sleep_after_seconds || runningSleepAfterInput.value || 600);
  runningSleepBrightnessInput.value = String(cfg.running_sleep_brightness == null ? (runningSleepBrightnessInput.value || 8) : cfg.running_sleep_brightness);
  syncGifFromSelect();
  setStatus("已保存并应用。", "ok");
  loadStatus().catch((err) => setRuntimeStatus("运行状态读取失败：" + err.message, "error"));
}

async function loadStatus(){
  const res = await fetch(API + "/status?_=" + Date.now(), {cache:"no-store"});
  if(!res.ok) throw new Error("HTTP " + res.status);
  const data = await res.json();
  const st = data.status || {};
  setText("dimmedValue", st.dimmed ? "已触发" : "未触发");
  setText("idleAgeValue", fmtSeconds(st.idle_age_seconds));
  setText("dueInValue", st.dimmed ? "0s" : fmtSeconds(st.due_in_seconds));
  setText("brightnessValue", st.current_brightness == null ? "--" : String(st.current_brightness));
  setText("sleepBrightnessValue", String(st.sleep_brightness == null ? "--" : st.sleep_brightness));
  setText("sleepProfileValue", st.sleep_allowed === false ? "blocked" : (st.sleep_profile || "--"));
  setText("runningValue", st.running_or_busy ? "yes" : "no");
  setText("signatureValue", String(st.last_activity_signature_len || 0));
  setRuntimeStatus(
    (st.sleep_enabled ? "休眠已启用" : "休眠未启用") +
    "，profile " + (st.sleep_profile || "--") +
    "，阈值 " + fmtSeconds(st.sleep_after_seconds) +
    "，最近错误 " + (st.last_error || "--"),
    st.dimmed ? "ok" : ""
  );
}

document.getElementById("configForm").addEventListener("submit", (ev) => {
  saveConfig(ev).catch((err) => setStatus(err.message, "error"));
});
document.getElementById("reloadButton").addEventListener("click", () => {
  loadConfig().catch((err) => setStatus("配置读取失败：" + err.message, "error"));
});
gifSelect.addEventListener("change", syncGifFromSelect);
gifToggle.addEventListener("change", syncGifFromToggle);
backgroundInput.addEventListener("change", syncBackgroundFromText);
backgroundColorInput.addEventListener("input", syncBackgroundFromPicker);
backgroundAlphaInput.addEventListener("input", syncBackgroundFromPicker);

loadConfig().catch((err) => setStatus("配置读取失败：" + err.message, "error"));
loadStatus().catch((err) => setRuntimeStatus("运行状态读取失败：" + err.message, "error"));
setInterval(() => {
  loadStatus().catch((err) => setRuntimeStatus("运行状态读取失败：" + err.message, "error"));
}, 2000);
</script>
</body>
</html>
]=]
  })
end

function Web.new(opts)
  opts = opts or {}
  local self = {
    app_state = opts.app_state,
    config = opts.config or {},
    config_path = opts.config_path or "/sd/apps/codex_buddy/config.json",
    route_base = opts.route_base or "/codex_buddy",
    api_prefix = (opts.route_base or "/codex_buddy") .. "/api",
    on_update = opts.on_update,
    routes = {},
    started = false,
  }

  function self:snapshot(ok, message)
    return {
      ok = ok ~= false,
      config = {
        bridge_url = self.config.bridge_url,
        character = self.config.character,
        use_gif = self.config.use_gif ~= false,
        background_rgba = self.config.background_rgba or "rgba(0,0,0,1)",
        sleep_enabled = self.config.sleep_enabled ~= false,
        sleep_while_running = self.config.sleep_while_running ~= false,
        sleep_after_seconds = number_value(self.config.sleep_after_seconds, 180, 10, 86400),
        sleep_brightness = number_value(self.config.sleep_brightness, 15, 0, 100),
        running_sleep_after_seconds = number_value(self.config.running_sleep_after_seconds, 600, 10, 86400),
        running_sleep_brightness = number_value(self.config.running_sleep_brightness, 8, 0, 100),
      },
      message = message or "",
    }
  end

  function self:register(method, route, handler)
    if not httpd or not httpd.dynamic then
      return false, "httpd missing"
    end
    local ok, err = pcall(function()
      return httpd.dynamic(method, route, handler)
    end)
    if not ok then
      return false, tostring(err)
    end
    if err then
      return false, tostring(err)
    end
    self.routes[#self.routes + 1] = { method = method, route = route }
    return true
  end

  function self:route_index(req)
    return response("200 OK", "text/html; charset=utf-8", build_html(self.api_prefix))
  end

  function self:route_config(req)
    local disk_cfg = read_config(self.config_path)
    if type(disk_cfg.bridge_url) == "string" and disk_cfg.bridge_url ~= "" then
      self.config.bridge_url = disk_cfg.bridge_url
    end
    if type(disk_cfg.character) == "string" and disk_cfg.character ~= "" then
      self.config.character = disk_cfg.character
    end
    if type(disk_cfg.use_gif) == "boolean" then
      self.config.use_gif = disk_cfg.use_gif
    end
    if type(disk_cfg.background_rgba) == "string" and disk_cfg.background_rgba ~= "" then
      self.config.background_rgba = disk_cfg.background_rgba
    elseif type(self.config.background_rgba) ~= "string" or self.config.background_rgba == "" then
      self.config.background_rgba = "rgba(0,0,0,1)"
    end
    if type(disk_cfg.sleep_enabled) == "boolean" then
      self.config.sleep_enabled = disk_cfg.sleep_enabled
    end
    if type(disk_cfg.sleep_while_running) == "boolean" then
      self.config.sleep_while_running = disk_cfg.sleep_while_running
    end
    if tonumber(disk_cfg.sleep_after_seconds) then
      self.config.sleep_after_seconds = number_value(disk_cfg.sleep_after_seconds, 180, 10, 86400)
    end
    if tonumber(disk_cfg.sleep_brightness) then
      self.config.sleep_brightness = number_value(disk_cfg.sleep_brightness, 15, 0, 100)
    end
    if tonumber(disk_cfg.running_sleep_after_seconds) then
      self.config.running_sleep_after_seconds = number_value(disk_cfg.running_sleep_after_seconds, 600, 10, 86400)
    end
    if tonumber(disk_cfg.running_sleep_brightness) then
      self.config.running_sleep_brightness = number_value(disk_cfg.running_sleep_brightness, 8, 0, 100)
    end
    return json_response("200 OK", self:snapshot(true, "loaded"))
  end

  function self:route_save(req)
    local q = parse_query(req and req.query or "")
    local bridge_url = trim(q.bridge_url)
    local character = trim(q.character)
    local use_gif = bool_value(q.use_gif, true)
    local background_rgba = trim(q.background_rgba)
    local sleep_enabled = bool_value(q.sleep_enabled, true)
    local sleep_while_running = bool_value(q.sleep_while_running, true)
    local sleep_after_seconds = number_value(q.sleep_after_seconds, 180, 10, 86400)
    local sleep_brightness = number_value(q.sleep_brightness, 15, 0, 100)
    local running_sleep_after_seconds = number_value(q.running_sleep_after_seconds, 600, 10, 86400)
    local running_sleep_brightness = number_value(q.running_sleep_brightness, 8, 0, 100)

    if bridge_url == "" or not bridge_url:match("^https?://") then
      return json_response("400 Bad Request", {
        ok = false,
        config = self.config,
        error = "Bridge URL 必须以 http:// 或 https:// 开头",
      })
    end
    if character == "" then
      character = "bufo"
    end
    if background_rgba == "" or not background_rgba:match("^rgba?%(") then
      background_rgba = "rgba(0,0,0,1)"
    end

    local config = read_config(self.config_path)
    config.bridge_url = bridge_url
    config.character = character
    config.use_gif = use_gif
    config.background_rgba = background_rgba
    config.sleep_enabled = sleep_enabled
    config.sleep_while_running = sleep_while_running
    config.sleep_after_seconds = sleep_after_seconds
    config.sleep_brightness = sleep_brightness
    config.running_sleep_after_seconds = running_sleep_after_seconds
    config.running_sleep_brightness = running_sleep_brightness

    local ok, err = write_config(self.config_path, config)
    if not ok then
      return json_response("500 Internal Server Error", {
        ok = false,
        config = self.config,
        error = "配置写入失败: " .. text_or(err, "unknown"),
      })
    end

    self.config.bridge_url = bridge_url
    self.config.character = character
    self.config.use_gif = use_gif
    self.config.background_rgba = background_rgba
    self.config.sleep_enabled = sleep_enabled
    self.config.sleep_while_running = sleep_while_running
    self.config.sleep_after_seconds = sleep_after_seconds
    self.config.sleep_brightness = sleep_brightness
    self.config.running_sleep_after_seconds = running_sleep_after_seconds
    self.config.running_sleep_brightness = running_sleep_brightness

    if self.on_update then
      pcall(self.on_update, self.config)
    end

    return json_response("200 OK", self:snapshot(true, "saved"))
  end

  function self:route_status(req)
    local st = self.app_state or {}
    local now = now_ms()
    local last_activity_ms = tonumber(st.last_activity_ms) or 0
    local idle_age_seconds = 0
    if last_activity_ms > 0 and now >= last_activity_ms then
      idle_age_seconds = math.floor((now - last_activity_ms) / 1000)
    end
    local snap = st.snapshot or {}
    local running_or_busy = false
    if (tonumber(snap.running) or 0) > 0 then
      running_or_busy = true
    elseif type(snap.pet) == "table" and snap.pet.state == "busy" then
      running_or_busy = true
    elseif st.pet_state == "busy" then
      running_or_busy = true
    end
    local profile = running_or_busy and "running" or "idle"
    local sleep_allowed = self.config.sleep_enabled ~= false
    if running_or_busy and self.config.sleep_while_running == false then
      sleep_allowed = false
    end
    local after = running_or_busy
      and number_value(self.config.running_sleep_after_seconds, 600, 10, 86400)
      or number_value(self.config.sleep_after_seconds, 180, 10, 86400)
    local sleep_brightness = running_or_busy
      and number_value(self.config.running_sleep_brightness, 8, 0, 100)
      or number_value(self.config.sleep_brightness, 15, 0, 100)
    local due_in = after - idle_age_seconds
    if due_in < 0 then due_in = 0 end

    return json_response("200 OK", {
      ok = true,
      status = {
        online = st.online == true,
        pet_state = st.pet_state or "",
        last_error = st.last_error or "",
        sleep_enabled = self.config.sleep_enabled ~= false,
        sleep_allowed = sleep_allowed,
        sleep_profile = profile,
        running_or_busy = running_or_busy,
        dimmed = st.dimmed == true,
        idle_age_seconds = idle_age_seconds,
        sleep_after_seconds = after,
        due_in_seconds = due_in,
        sleep_brightness = sleep_brightness,
        current_brightness = get_brightness(),
        normal_brightness = st.normal_brightness,
        last_activity_signature_len = type(st.last_activity_signature) == "string" and #st.last_activity_signature or 0,
      },
      message = "loaded",
    })
  end

  function self:start()
    if self.started then
      return
    end
    if not httpd or not httpd.start then
      return
    end

    pcall(function()
      httpd.start({
        webroot = "/sd",
        auto_index = httpd.INDEX_NONE,
        max_handlers = 64,
      })
    end)

    self:register(httpd.GET, self.route_base, function(req) return self:route_index(req) end)
    self:register(httpd.GET, self.route_base .. "/", function(req) return self:route_index(req) end)
    self:register(httpd.GET, self.api_prefix .. "/config", function(req) return self:route_config(req) end)
    self:register(httpd.GET, self.api_prefix .. "/status", function(req) return self:route_status(req) end)
    self:register(httpd.GET, self.api_prefix .. "/save", function(req) return self:route_save(req) end)
    self:register(httpd.GET, self.api_prefix .. "/health", function(req)
      return response("200 OK", "text/plain; charset=utf-8", "ok")
    end)

    if app and app.set_webui then
      pcall(function() app.set_webui(true) end)
    end
    self.started = true
  end

  function self:stop(reason)
    if httpd and httpd.unregister then
      for i = #self.routes, 1, -1 do
        local item = self.routes[i]
        pcall(function() httpd.unregister(item.method, item.route) end)
      end
    end
    self.routes = {}
    if app and app.set_webui then
      pcall(function() app.set_webui(false) end)
    end
    self.started = false
  end

  return self
end

return Web

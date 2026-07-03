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

  local config = value.config or value
  return string.format(
    '{"ok":%s,"config":{"bridge_url":"%s","character":"%s","use_gif":%s},"error":"%s","message":"%s"}',
    value.ok == false and "false" or "true",
    json_escape(config.bridge_url),
    json_escape(config.character),
    config.use_gif == false and "false" or "true",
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
      '{"bridge_url":"%s","character":"%s","use_gif":%s}',
      json_escape(config.bridge_url),
      json_escape(config.character),
      config.use_gif == false and "false" or "true"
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
.note{margin:14px 0 0;padding:10px;border-left:3px solid var(--blue);border-radius:var(--radius);background:#eef6ff;color:#385c7e;font-size:13px}
.code{display:block;margin-top:6px;padding:8px 10px;border-radius:var(--radius);background:#111827;color:#e5eefb;font:12px/1.45 ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace;overflow-wrap:anywhere}
.footer{margin-top:14px;color:#8a94a6;font-size:12px;text-align:center}
@media(max-width:640px){.page{width:min(100% - 20px,860px);padding-top:14px}.top{align-items:flex-start}.grid2{grid-template-columns:1fr}h1{font-size:24px}}
</style>
</head>
<body>
<main class="page">
  <header class="top">
    <div>
      <h1>Codex Buddy 配置</h1>
      <p class="summary">调整设备端连接的电脑 bridge，以及角色显示方式。</p>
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

      <div class="actions">
        <button class="primary" type="submit">保存并应用</button>
        <button type="button" id="reloadButton">重新读取</button>
      </div>
      <div class="status" id="statusLine" role="status" aria-live="polite">正在读取配置...</div>
    </form>

    <p class="note">保存后设备会立即使用新配置。Bridge 服务仍需在电脑端运行，例如：<code class="code">python src/bridge_server.py --host 0.0.0.0 --port 8788</code></p>
  </section>
  <div class="footer">Open source license: GPL-3.0 · github.com/clocteck</div>
</main>

<script>
const API = "]=], api_prefix, [=[";
const bridgeInput = document.getElementById("bridgeInput");
const characterInput = document.getElementById("characterInput");
const gifSelect = document.getElementById("gifSelect");
const gifToggle = document.getElementById("gifToggle");
const statusLine = document.getElementById("statusLine");

function setStatus(text, tone){
  statusLine.textContent = text || "";
  statusLine.className = "status " + (tone || "");
}

function syncGifFromSelect(){
  gifToggle.checked = gifSelect.value !== "false";
}

function syncGifFromToggle(){
  gifSelect.value = gifToggle.checked ? "true" : "false";
}

async function loadConfig(){
  const res = await fetch(API + "/config?_=" + Date.now(), {cache:"no-store"});
  if(!res.ok) throw new Error("HTTP " + res.status);
  const data = await res.json();
  const cfg = data.config || {};
  bridgeInput.value = cfg.bridge_url || "";
  characterInput.value = cfg.character || "bufo";
  gifSelect.value = cfg.use_gif === false ? "false" : "true";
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
    use_gif: gifSelect.value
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
  syncGifFromSelect();
  setStatus("已保存并应用。", "ok");
}

document.getElementById("configForm").addEventListener("submit", (ev) => {
  saveConfig(ev).catch((err) => setStatus(err.message, "error"));
});
document.getElementById("reloadButton").addEventListener("click", () => {
  loadConfig().catch((err) => setStatus("配置读取失败：" + err.message, "error"));
});
gifSelect.addEventListener("change", syncGifFromSelect);
gifToggle.addEventListener("change", syncGifFromToggle);

loadConfig().catch((err) => setStatus("配置读取失败：" + err.message, "error"));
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
    return json_response("200 OK", self:snapshot(true, "loaded"))
  end

  function self:route_save(req)
    local q = parse_query(req and req.query or "")
    local bridge_url = trim(q.bridge_url)
    local character = trim(q.character)
    local use_gif = bool_value(q.use_gif, true)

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

    local config = read_config(self.config_path)
    config.bridge_url = bridge_url
    config.character = character
    config.use_gif = use_gif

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

    if self.on_update then
      pcall(self.on_update, self.config)
    end

    return json_response("200 OK", self:snapshot(true, "saved"))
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

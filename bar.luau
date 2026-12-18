--!nonstrict
local credsPath = noctalia.expandPath("~/.claude/.credentials.json")
local busy = false
local last = nil
local lastAt = nil

local function daysFromCivil(y, m, d)
  if m <= 2 then
    y -= 1
  end
  local era = y // 400
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = (153 * mp + 2) // 5 + d - 1
  local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
  return era * 146097 + doe - 719468
end

local function parseIso(s)
  if type(s) ~= "string" then
    return nil
  end
  local y, mo, d, h, mi, se = string.match(s, "^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then
    return nil
  end
  local t = daysFromCivil(tonumber(y), tonumber(mo), tonumber(d)) * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(se)
  local sign, oh, om = string.match(s, "([+-])(%d%d):?(%d%d)$")
  if sign then
    local off = tonumber(oh) * 3600 + tonumber(om) * 60
    t -= if sign == "+" then off else -off
  end
  return t
end

local function pct(w)
  if type(w) == "table" and type(w.utilization) == "number" then
    return math.floor(w.utilization + 0.5)
  end
  return nil
end

local function fmtPct(p)
  return if p then tostring(p) .. "%" else "--"
end

local function resetText(w)
  local t = type(w) == "table" and parseIso(w.resets_at) or nil
  if not t then
    return ""
  end
  local sameDay = noctalia.formatTime("%F", t) == noctalia.formatTime("%F")
  return " · resets " .. noctalia.formatTime(if sameDay then "%H:%M" else "%a %H:%M", t)
end

local function showError(msg)
  barWidget.setGlyph("sparkles")
  barWidget.setText("!")
  barWidget.setColor("on_surface")
  barWidget.setGlyphColor("#D97757", "script")
  barWidget.setTooltip({ { value = msg } })
end

local function render(data, note)
  local s, w = pct(data.five_hour), pct(data.seven_day)
  barWidget.setGlyph("sparkles")
  barWidget.setText(fmtPct(s) .. " · " .. fmtPct(w))
  barWidget.setColor(if note then "error" else "on_surface")
  barWidget.setGlyphColor("#D97757", "script")
  local rows = {
    { key = "Session (5h)", value = fmtPct(s) .. resetText(data.five_hour) },
    { key = "Weekly", value = fmtPct(w) .. resetText(data.seven_day) },
    { key = "Last fetched", value = noctalia.formatTime("%Y-%m-%d %H:%M", lastAt) },
  }
  if note then
    table.insert(rows, { key = "Error", value = note })
  end
  barWidget.setTooltip(rows)
end

local function fail(note)
  if last then
    render(last, note)
  else
    showError("Claude: " .. note)
  end
end

local function readToken()
  local ok, raw = pcall(noctalia.readFile, credsPath)
  if not ok or type(raw) ~= "string" then
    return nil
  end
  local okj, creds = pcall(noctalia.json.decode, raw)
  if not okj or type(creds) ~= "table" or type(creds.claudeAiOauth) ~= "table" then
    return nil
  end
  local token = creds.claudeAiOauth.accessToken
  return if type(token) == "string" and token ~= "" then token else nil
end

local function refresh()
  if busy then
    return
  end
  local token = readToken()
  if not token then
    fail("no credentials (~/.claude/.credentials.json)")
    return
  end
  busy = true
  local started = noctalia.http({
    url = "https://api.anthropic.com/api/oauth/usage",
    method = "GET",
    headers = { "Authorization: Bearer " .. token, "anthropic-beta: oauth-2025-04-20" },
  }, function(r)
    busy = false
    if r.status == 401 then
      fail("token expired — run claude to refresh")
      return
    end
    if not r.ok or (r.status and (r.status < 200 or r.status >= 300)) then
      fail("request failed (HTTP " .. tostring(r.status or "?") .. ")")
      return
    end
    local ok, data = pcall(noctalia.json.decode, r.body or "")
    if not ok or type(data) ~= "table" then
      fail("invalid response")
      return
    end
    last = data
    lastAt = noctalia.nowMs() // 1000
    render(data, nil)
  end)
  if started == false then
    busy = false
    fail("request could not start")
  end
end

function update()
  noctalia.setUpdateInterval(120000)
  refresh()
end

function onClick()
  refresh()
end

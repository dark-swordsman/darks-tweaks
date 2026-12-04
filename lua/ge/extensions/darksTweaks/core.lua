-- darksTweaks_core: loads every tweak in tweaks/, turns them on and off, and tells the panel how each one is doing.
--
-- A tweak is a module returning a table:
--   id, name, description      strings (description names the exact functions it hooks)
--   defaultEnabled             false to start off (default on)
--   check()                    -> nil when its hook targets exist, else a reason string (shown as "inactive")
--   install(ctx), uninstall(ctx)
--   update(ctx, dt)            optional, every frame while installed
--   settings                   optional list of number settings the panel shows:
--                              { key, label, min, max, step, default, unit (optional) }
--   onSettings(ctx)            optional, after the user changed a setting while installed
-- ctx: ctx.applied(msg), ctx.error(msg), ctx.inactive(reason), ctx.log(msg), ctx.settings (key -> current value).
-- Every call into a tweak goes through pcall: a broken tweak shows its error, the others keep working.

local M = {}

local TWEAK_DIR = '/lua/ge/extensions/darksTweaks/tweaks/'
local SETTINGS_FILE = '/settings/darksTweaks.json'
local RECHECK_S = 2        -- how often an inactive tweak looks for its targets again
local ANNOUNCE_S = 1       -- at most this often a state push to the panel while nothing changed

local tweaks = {}          -- id -> { mod, ctx, status }
local order = {}           -- ids, in load order
local settings = { enabled = {} }
local panelOpen = false
local dirty = true
local recheckIn = 0

local function log(level, msg) _G.log(level, 'darksTweaks', msg) end
local function now() return os.date('%H:%M:%S') end

local function loadSettings()
  local ok, data = pcall(jsonReadFile, SETTINGS_FILE)
  if ok and type(data) == 'table' then
    settings = data
    settings.enabled = type(settings.enabled) == 'table' and settings.enabled or {}
  end
  settings.values = type(settings.values) == 'table' and settings.values or {}
end

local function saveSettings()
  local ok, err = pcall(jsonWriteFile, SETTINGS_FILE, settings, true)
  if not ok then log('E', 'could not save ' .. SETTINGS_FILE .. ': ' .. tostring(err)) end
end

-- the tweak's settings: saved values clamped to their range, defaults for the rest
local function resolveSettings(t)
  local out = {}
  local saved = type(settings.values[t.mod.id]) == 'table' and settings.values[t.mod.id] or {}
  for _, def in ipairs(t.mod.settings or {}) do
    local v = tonumber(saved[def.key])
    if v == nil then v = def.default end
    if def.min then v = math.max(def.min, v) end
    if def.max then v = math.min(def.max, v) end
    out[def.key] = v
  end
  return out
end

local function isEnabled(t)
  local v = settings.enabled[t.mod.id]
  if v == nil then return t.mod.defaultEnabled ~= false end
  return v == true
end

-- What the panel shows (status.state): 'disabled' | 'inactive' (targets missing) | 'error' | 'ok'.
-- t.broken: a framework-caught failure (check/install/update threw). The tweak is uninstalled and stays in error
--   until it is toggled off and on.
-- t.reported: what the tweak itself last reported while installed ({state, reason}; nil = fine).
local function setState(t, state, reason)
  local s = t.status
  if s.state ~= state or s.reason ~= reason then
    s.state, s.reason = state, reason
    log(state == 'error' and 'E' or 'I', t.mod.id .. ': ' .. state .. (reason and (' (' .. reason .. ')') or ''))
    dirty = true
  end
end

local function showInstalled(t)
  local r = t.reported
  if r then setState(t, r.state, r.reason) else setState(t, 'ok', nil) end
end

local function fail(t, where, err)
  local msg = where .. ': ' .. tostring(err)
  t.status.lastError, t.status.lastErrorAt = msg, now()
  t.broken = msg
  if t.installed and where ~= 'uninstall' then
    t.installed = false
    pcall(t.mod.uninstall, t.ctx)   -- best effort; its own failure is already the story
  end
  t.installed = false
  setState(t, 'error', msg)
end

-- run a tweak function in pcall; false on error (the tweak is then marked broken)
local function call(t, name, ...)
  local f = t.mod[name]
  if type(f) ~= 'function' then return true, nil end
  local ok, res = pcall(f, ...)
  if not ok then fail(t, name, res); return false end
  return true, res
end

local function makeCtx(t)
  local ctx = {}
  function ctx.log(msg) log('I', t.mod.id .. ': ' .. tostring(msg)) end
  function ctx.applied(msg)
    t.status.lastApplied, t.status.lastAppliedAt = tostring(msg), now()
    log('I', t.mod.id .. ': applied: ' .. tostring(msg))
    dirty = true
  end
  function ctx.error(msg)
    t.status.lastError, t.status.lastErrorAt = tostring(msg), now()
    t.reported = { state = 'error', reason = tostring(msg) }
    if t.installed then showInstalled(t) end
  end
  function ctx.inactive(reason)
    t.reported = { state = 'inactive', reason = tostring(reason) }
    if t.installed then showInstalled(t) end
  end
  function ctx.ok()
    t.reported = nil
    if t.installed then showInstalled(t) end
  end
  return ctx
end

local function uninstall(t)
  t.reported = nil
  if t.installed then
    t.installed = false
    call(t, 'uninstall', t.ctx)
  end
end

-- install when enabled and its targets exist; otherwise say why not
local function refresh(t)
  if not isEnabled(t) then
    uninstall(t)
    if not t.broken then setState(t, 'disabled', nil) end
    return
  end
  if t.broken then return end
  local ok, reason = call(t, 'check')
  if not ok then return end
  if reason then
    uninstall(t)
    setState(t, 'inactive', reason)
    return
  end
  if not t.installed then
    t.installed = true
    if not call(t, 'install', t.ctx) then return end
  end
  showInstalled(t)
end

local function loadTweaks()
  local files = FS:findFiles(TWEAK_DIR, '*.lua', 0, true, false) or {}
  table.sort(files)
  for _, path in ipairs(files) do
    local modName = path:gsub('^/lua/ge/extensions/', ''):gsub('%.lua$', '')
    package.loaded[modName] = nil  -- (a GE Lua reload should pick up edits)
    local ok, mod = pcall(require, modName)
    if not ok or type(mod) ~= 'table' or type(mod.id) ~= 'string' then
      local id = path:match('([^/]+)%.lua$')
      local t = { mod = { id = id, name = id, description = '' }, status = {} }
      tweaks[id] = t
      order[#order + 1] = id
      fail(t, 'load', ok and 'module did not return a tweak table with an id' or mod)
    elseif tweaks[mod.id] then
      log('E', 'duplicate tweak id ' .. mod.id .. ' in ' .. path .. '; skipped')
    else
      local t = { mod = mod, status = { state = 'disabled' } }
      t.ctx = makeCtx(t)
      t.ctx.settings = resolveSettings(t)
      tweaks[mod.id] = t
      order[#order + 1] = mod.id
    end
  end
  log('I', 'loaded ' .. #order .. ' tweak(s)')
end

local function settingsForPanel(t)
  local list = {}
  for _, def in ipairs(t.mod.settings or {}) do
    list[#list + 1] = { key = def.key, label = def.label or def.key, min = def.min, max = def.max, step = def.step,
      unit = def.unit, default = def.default, value = t.ctx and t.ctx.settings[def.key] }
  end
  return list
end

local function stateForPanel()
  local list = {}
  for _, id in ipairs(order) do
    local t = tweaks[id]
    local s = t.status
    list[#list + 1] = {
      id = id, name = t.mod.name or id, description = t.mod.description or '',
      enabled = t.ctx ~= nil and isEnabled(t), state = s.state, reason = s.reason,
      settings = settingsForPanel(t),
      lastError = s.lastError, lastErrorAt = s.lastErrorAt,
      lastApplied = s.lastApplied, lastAppliedAt = s.lastAppliedAt,
    }
  end
  return { tweaks = list }
end

local announceIn = 0
local function announce()
  dirty = false
  announceIn = ANNOUNCE_S
  if panelOpen then guihooks.trigger('DarksTweaksState', stateForPanel()) end
end

-- ---- called by the panel -------------------------------------------------------------------------

function M.hello(open)
  panelOpen = open ~= false
  if panelOpen then announce() end
end

function M.setEnabled(id, on)
  local t = tweaks[id]
  if not t or not t.ctx then return end
  settings.enabled[id] = on == true
  saveSettings()
  t.broken = nil   -- a toggle retries a tweak that failed
  refresh(t)
  announce()
end

function M.setSetting(id, key, value)
  local t = tweaks[id]
  if not t or not t.ctx then return end
  local known = false
  for _, def in ipairs(t.mod.settings or {}) do if def.key == key then known = true end end
  if not known or tonumber(value) == nil then
    log('W', 'setSetting ignored: ' .. tostring(id) .. '.' .. tostring(key) .. ' = ' .. tostring(value))
    return
  end
  settings.values[id] = type(settings.values[id]) == 'table' and settings.values[id] or {}
  settings.values[id][key] = tonumber(value)
  t.ctx.settings = resolveSettings(t)
  settings.values[id][key] = t.ctx.settings[key]   -- (save what's used: clamped to its range)
  log('I', id .. ': setting ' .. key .. ' = ' .. tostring(t.ctx.settings[key]))
  saveSettings()
  if t.installed then call(t, 'onSettings', t.ctx) end
  dirty = true
  announce()
end

-- ---- called by tweaks' vehicle-side code (obj:queueGameEngineLua) ----------------------------------

-- kind: 'applied' | 'ok' | 'inactive' | 'error'
function M.vehicleReport(id, kind, msg)
  local t = tweaks[id]
  if not t or not t.ctx or not t.installed then return end
  if kind == 'applied' then t.ctx.applied(msg)
  elseif kind == 'ok' then t.ctx.ok()
  elseif kind == 'inactive' then t.ctx.inactive(msg)
  elseif kind == 'error' then t.ctx.error(msg)
  end
end

-- ---- extension hooks ---------------------------------------------------------------------------

function M.onExtensionLoaded()
  loadSettings()
  loadTweaks()
  for _, id in ipairs(order) do if tweaks[id].ctx then refresh(tweaks[id]) end end
end

function M.onExtensionUnloaded()
  for _, id in ipairs(order) do if tweaks[id].ctx then uninstall(tweaks[id]) end end
end

function M.onUpdate(dtReal)
  recheckIn = recheckIn - dtReal
  local recheck = recheckIn <= 0
  if recheck then recheckIn = RECHECK_S end
  for _, id in ipairs(order) do
    local t = tweaks[id]
    if t.ctx then
      if t.installed then
        call(t, 'update', t.ctx, dtReal)
        if recheck then refresh(t) end      -- (a target can vanish: BeamNG.Earth unloaded or updated)
      elseif recheck and not t.broken and t.status.state == 'inactive' then
        refresh(t)
      end
    end
  end
  announceIn = announceIn - dtReal
  if dirty and announceIn <= 0 then announce() end
end

return M

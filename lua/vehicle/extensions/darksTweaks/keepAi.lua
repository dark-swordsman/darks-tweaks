-- darksTweaks_keepAi (vehicle Lua): the vehicle-side half of the "Autodrive keeps my AI settings" tweak
-- (GE side: lua/ge/extensions/darksTweaks/tweaks/autodriveKeepsAi.lua, which loads this into the player's vehicle).
--
-- What the user set: the last values that reached ai.setAggression / ai.setSpeed / ai.setSpeedMode (what the
-- game's AI panel calls) from outside Autodrive. driveUsingPath sets the same fields through ai.lua's local
-- functions, so those calls never pass through our wrappers. Nothing the user didn't touch is ever restored:
-- copying whatever is current would copy Autodrive's own 0.3 / 'legal' back, or the game defaults (speed mode Off).
--
-- How: while beamngEarth_autodrive.drive runs, ai.driveUsingPath is wrapped so the restart starts with the user's
-- values in its arguments (aggression, routeSpeed, routeSpeedMode) instead of Autodrive's 0.3 / 'legal'. The AI
-- and the panel then never see Autodrive's values (no flicker, one stateChanged). As a safety net, values are also
-- put back after drive returned 'start' if anything still differs, and once right after we wrap a freshly loaded
-- autodrive extension while the AI is driving, because gps.lua loads it and calls drive() in the same command,
-- before our per-frame check can wrap it.
--
-- Autodrive's approach() sets speed mode 'limit' near the destination (only when a test speed is set); calls
-- during drive()/approach() are not recorded as the user's.

local M = {}

local TWEAK = 'autodriveKeepsAi'
local SETTERS = {                       -- ai function -> where it lands on the ai table
  setAggression = 'extAggression',
  setSpeed = 'routeSpeed',
  setSpeedMode = 'speedMode',
}

local user = {}        -- field -> { value = v } (a box: speedMode nil is a real choice, "Off")
local quiet = 0        -- > 0 while Autodrive's own code runs
local hooked           -- the beamngEarth_autodrive table we last looked at
local ready            -- the ai setters are wrapped; nothing runs otherwise
local lastState        -- the last 'ok' / 'inactive' / 'error' report, to send each only once

local function report(kind, msg)
  if kind ~= 'applied' then
    local key = kind .. '|' .. tostring(msg)
    if key == lastState then return end
    lastState = key
  end
  obj:queueGameEngineLua(string.format('if darksTweaks_core then darksTweaks_core.vehicleReport(%q, %q, %q) end',
    TWEAK, kind, tostring(msg or '')))
end

-- ---- the ai setters ------------------------------------------------------------------------------
-- Originals are kept on the ai table itself, so a reload of this extension without a clean unload (vehicle
-- Lua errors, a second load) still finds them instead of wrapping our own wrapper.

local function wrapSetters()
  if type(ai) ~= 'table' then return 'vehicle has no ai module' end
  for name in pairs(SETTERS) do
    if type(ai[name]) ~= 'function' then return 'ai.' .. name .. ' is missing (the game changed)' end
  end
  local orig = rawget(ai, '_darksTweaksOrig') or {}
  ai._darksTweaksOrig = orig
  for name, field in pairs(SETTERS) do
    orig[name] = orig[name] or ai[name]
    local f = orig[name]
    ai[name] = function(...)
      local r = f(...)
      if quiet == 0 then user[field] = { value = ai[field] } end
      return r
    end
  end
end

local function unwrapSetters()
  local orig = type(ai) == 'table' and rawget(ai, '_darksTweaksOrig')
  if not orig then return end
  for name, f in pairs(orig) do ai[name] = f end
  ai._darksTweaksOrig = nil
end

-- ---- restoring -----------------------------------------------------------------------------------

local function fmt(field, v)
  if field == 'extAggression' then return string.format('Risk %.2f', v) end
  if field == 'routeSpeed' then return v and string.format('speed %.0f km/h', v * 3.6) or 'speed none' end
  return 'speed mode ' .. (v or 'off')
end

local function restore(why)
  local orig = ai._darksTweaksOrig
  local done = {}
  for name, field in pairs(SETTERS) do
    local u = user[field]
    if u and ai[field] ~= u.value then
      orig[name](u.value)
      done[#done + 1] = fmt(field, u.value)
    end
  end
  if #done == 0 then return end
  table.sort(done)
  ai.stateChanged()
  report('applied', why .. ': put back ' .. table.concat(done, ', '))
end

local function safeRestore(why)
  local ok, err = pcall(restore, why)
  if ok then report('ok') else report('error', 'restore failed: ' .. tostring(err)) end
end

-- ---- wrapping Autodrive --------------------------------------------------------------------------

-- the restart's arguments with the user's values in place of Autodrive's (fields the user never set stay as given)
local ARGS = { extAggression = 'aggression', routeSpeed = 'routeSpeed', speedMode = 'routeSpeedMode' }
local swapped = {}   -- what the last swap changed, for the panel

local function withUserValues(arg)
  if type(arg) ~= 'table' then return arg end
  local out = {}
  for k, v in pairs(arg) do out[k] = v end
  for field, key in pairs(ARGS) do
    local u = user[field]
    if u and out[key] ~= u.value then
      out[key] = u.value
      swapped[#swapped + 1] = fmt(field, u.value)
    end
  end
  return out
end

-- run Autodrive's function with the ai setters not recording, and (when swap) ai.driveUsingPath given the
-- user's values. Both are undone before returning, also when Autodrive's code throws.
local function quietly(swap, f, ...)
  quiet = quiet + 1
  local origDUP = swap and ai.driveUsingPath
  if origDUP then
    ai.driveUsingPath = function(arg, ...)
      local ok, swappedArg = pcall(withUserValues, arg)
      if not ok then
        report('error', 'could not swap in your values: ' .. tostring(swappedArg))
        swappedArg = arg   -- (Autodrive's restart still happens; safeRestore below fixes the values)
      end
      return origDUP(swappedArg, ...)
    end
  end
  local res = { pcall(f, ...) }
  if origDUP then ai.driveUsingPath = origDUP end
  quiet = quiet - 1
  if not res[1] then error(res[2], 0) end   -- Autodrive's own error: pass it on unchanged
  return unpack(res, 2, table.maxn(res))
end

local function wrapAutodrive(ad)
  if type(ad.drive) ~= 'function' or type(ad.approach) ~= 'function' then
    return 'beamngEarth_autodrive.drive / .approach missing (BeamNG.Earth changed)'
  end
  local orig = rawget(ad, '_darksTweaksOrig') or { drive = ad.drive, approach = ad.approach }
  ad._darksTweaksOrig = orig
  ad.drive = function(...)
    swapped = {}
    local action = quietly(true, orig.drive, ...)
    if action == 'start' then
      if #swapped > 0 then
        table.sort(swapped)
        report('applied', 'Autodrive restarted its route with your ' .. table.concat(swapped, ', '))
      end
      safeRestore('Autodrive restarted its route')   -- (normally nothing left to do)
    end
    return action
  end
  ad.approach = function(...) return quietly(false, orig.approach, ...) end
end

local function unwrapAutodrive(ad)
  local orig = type(ad) == 'table' and rawget(ad, '_darksTweaksOrig')
  if not orig then return end
  ad.drive, ad.approach = orig.drive, orig.approach
  ad._darksTweaksOrig = nil
end

-- every frame: a cheap global lookup. Autodrive's extension loads lazily and can be reloaded.
local function ensureHooked()
  local ad = rawget(_G, 'beamngEarth_autodrive')
  if ad == hooked then return end
  hooked = ad
  if not ad then return end
  local err = wrapAutodrive(ad)
  if err then report('inactive', err); return end
  report('ok')
  if ai.mode == 'manual' then safeRestore('Autodrive started') end
end

-- ---- extension hooks -----------------------------------------------------------------------------

function M.onExtensionLoaded()
  local err = wrapSetters()
  if err then report('inactive', err); return end
  ready = true
  report('ok')
  ensureHooked()
end

function M.onExtensionUnloaded()
  unwrapAutodrive(hooked)
  unwrapSetters()
  hooked, ready = nil, nil
end

function M.updateGFX()
  if not ready then return end
  if quiet ~= 0 then quiet = 0 end   -- (never stuck: a frame boundary is outside Autodrive's calls)
  local ok, err = pcall(ensureHooked)
  if not ok then report('error', 'hook failed: ' .. tostring(err)) end
end

return M

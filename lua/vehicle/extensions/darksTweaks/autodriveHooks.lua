-- darksTweaks_autodriveHooks (vehicle Lua): the vehicle side of the tweaks that change BeamNG.Earth's Autodrive.
-- GE tweaks load it into the player's vehicle and switch features with configure(feature, config | nil)
-- (lua/ge/extensions/darksTweaks/lib/autodriveHooks.lua). Hooks are in place only while a feature is on.
--
-- Features:
--   keepAi       "Autodrive keeps my AI settings": restarts use the Risk / route speed / speed mode the user set.
--   dynamicRisk  "Dynamic Risk": while Autodrive drives, Risk wanders within a range (docs/feature-specs/dynamic-risk.md).
--
-- What the user set: the last values that reached ai.setAggression / ai.setSpeed / ai.setSpeedMode (what the game's
-- AI panel calls) from outside Autodrive and outside this file. driveUsingPath sets the same fields through
-- ai.lua's local functions, so those calls never pass through our wrappers. Nothing the user didn't touch is ever
-- restored: copying whatever is current would copy Autodrive's own 0.3 / 'legal' back, or the game defaults.
--
-- How restarts get our values: while beamngEarth_autodrive.drive runs, ai.driveUsingPath is wrapped so the
-- restart's arguments (aggression, routeSpeed, routeSpeedMode) carry them instead of Autodrive's 0.3 / 'legal'.
-- As a safety net, values are also put back after drive returned 'start' if anything still differs, and once right
-- after we wrap a freshly loaded autodrive extension while the AI is driving: gps.lua loads it and calls drive()
-- in the same command, before our per-frame check can wrap it.
--
-- Autodrive's approach() sets speed mode 'limit' near the destination (only when a test speed is set); calls
-- during Autodrive's functions are not recorded as the user's.

local M = {}

local TWEAKS = { keepAi = 'autodriveKeepsAi', dynamicRisk = 'dynamicRisk' }   -- feature -> tweak id (for reports)
local SETTERS = {                       -- ai function -> where it lands on the ai table
  setAggression = 'extAggression',
  setSpeed = 'routeSpeed',
  setSpeedMode = 'speedMode',
}
local ARGS = { extAggression = 'aggression', routeSpeed = 'routeSpeed', speedMode = 'routeSpeedMode' }
local APPLY_EVERY = 2   -- s between Risk changes: each one pushes AIStateChange to the AI panel

local features = {}    -- feature -> config (true for keepAi)
local user = {}        -- field -> { value = v } (a box: speedMode nil is a real choice, "Off")
local quiet = 0        -- > 0 while Autodrive's own code runs
local hooksOn          -- the ai setters are wrapped
local hooked           -- the beamngEarth_autodrive table we last looked at
local driving          -- Autodrive's last drive() left the AI driving (not stopped, arrived or waiting)
local lastState = {}   -- tweak id -> last 'ok' / 'inactive' / 'error' report, to send each only once

local function report(feature, kind, msg)
  local tweak = TWEAKS[feature]
  if kind ~= 'applied' then
    local key = kind .. '|' .. tostring(msg)
    if key == lastState[tweak] then return end
    lastState[tweak] = key
  end
  obj:queueGameEngineLua(string.format('if darksTweaks_core then darksTweaks_core.vehicleReport(%q, %q, %q) end',
    tweak, kind, tostring(msg or '')))
end

local function reportAll(kind, msg)
  for feature in pairs(features) do report(feature, kind, msg) end
end

local function fmt(field, v)
  if field == 'extAggression' then return string.format('Risk %.2f', v) end
  if field == 'routeSpeed' then return v and string.format('speed %.0f km/h', v * 3.6) or 'speed none' end
  return 'speed mode ' .. (v or 'off')
end

-- ---- Dynamic Risk --------------------------------------------------------------------------------

local dyn = { key = nil, running = false }

local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end

-- own generator (Park-Miller), seeded by GE: the vehicle VM's math.random isn't seeded, so every session would
-- replay the same Risk sequence
local rngState = 1
local function rand()
  rngState = (rngState * 16807) % 2147483647
  return rngState / 2147483647
end

-- the config with its pairs in order (min <= max) and the step as a share of the range
local function normalize(c)
  local lo, hi = math.min(c.min, c.max), math.max(c.min, c.max)
  return {
    min = lo, max = hi,
    holdMin = math.min(c.holdMin, c.holdMax), holdMax = math.max(c.holdMin, c.holdMax),
    step = clamp(c.stepPct / 100, 0, 1) * (hi - lo),
    lean = clamp(c.lean, 0.05, 0.95),
    ease = math.max(0, c.ease),
    seed = math.floor(tonumber(c.seed) or 1) % 2147483646 + 1,
    speedFrom = tonumber(c.speedFrom) or 0.5,
    speedStep = math.max(0, tonumber(c.speedStepPct) or 0) / 100,
  }
end

local function configKey(c)
  local keys, parts = {}, {}
  for k in pairs(c) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do parts[#parts + 1] = k .. '=' .. tostring(c[k]) end
  return table.concat(parts, ',')
end

-- average position in the range = lean: E[u^k] = 1/(k+1)
local function candidate(c)
  return c.min + (c.max - c.min) * rand() ^ (1 / c.lean - 1)
end

local function setRisk(v)
  dyn.current = v
  dyn.sinceApply = 0
  if math.abs((ai.extAggression or 0) - v) > 0.001 then ai._darksTweaksOrig.setAggression(v) end
end

local function updateDynamic(dt)
  local c = dyn.cfg
  if not c then return end
  if not (driving and ai.mode == 'manual') then dyn.running = false; return end
  if not dyn.running then
    dyn.running, dyn.phase = true, 'hold'
    dyn.hold = c.holdMin + rand() * (c.holdMax - c.holdMin)
    setRisk(candidate(c))
    report('dynamicRisk', 'applied', string.format('Autodrive driving: Risk %.2f, hold %.0f s', dyn.current, dyn.hold))
    return
  end
  dyn.sinceApply = dyn.sinceApply + dt
  if dyn.phase == 'hold' then
    dyn.hold = dyn.hold - dt
    if dyn.hold > 0 then return end
    local s = c.step
    dyn.from = dyn.current
    dyn.target = clamp(clamp(candidate(c), dyn.current - s, dyn.current + s), c.min, c.max)
    dyn.phase, dyn.easeT, dyn.sinceApply = 'ease', 0, 0
    dyn.nextHold = c.holdMin + rand() * (c.holdMax - c.holdMin)
    report('dynamicRisk', 'applied', string.format('Risk %.2f → %.2f over %.0f s, then hold %.0f s',
      dyn.from, dyn.target, c.ease, dyn.nextHold))
  else
    dyn.easeT = dyn.easeT + dt
    if dyn.sinceApply < APPLY_EVERY then return end
    local t = c.ease > 0 and math.min(1, dyn.easeT / c.ease) or 1
    setRisk(dyn.from + (dyn.target - dyn.from) * t * t * (3 - 2 * t))
    if t >= 1 then dyn.phase, dyn.hold = 'hold', dyn.nextHold end
  end
end

-- ---- Dynamic Risk: route speed from Risk ---------------------------------------------------------
-- Up to speedFrom: the stock 'legal' mode (each road's limit, slowing ahead of lower ones). Above it, each full 0.1
-- adds speedStep: mode 'limit' with routeSpeed = factor x the lowest speed limit within braking distance ahead along
-- Autodrive's path (so it still slows before a lower-limit road, as 'legal' would). Rechecked every SPEED_EVERY s;
-- setSpeed / setSpeedMode don't notify the AI panel, so only a mode or step change calls stateChanged.

local SPEED_EVERY = 1
local LOOK_DECEL = 3       -- m/s^2 assumed for "could need to brake for"
local LOOK_MIN_M = 150

local pathIds              -- the node ids Autodrive last gave the AI
local spd = { active = false, sinceCheck = 0 }   -- active: we set the speed; mode, speed, steps: what we set

local function speedActive() return dyn.cfg and dyn.cfg.speedStep > 0 and dyn.running end

-- the lowest edge speed limit (m/s) along pathIds from the car to `ahead` m on, nil when unknown
local function limitAhead(ahead)
  local md = mapmgr.mapData
  if not (pathIds and md and md.graph and md.positions) then return nil end
  local p = obj:getPosition()
  local best, bestD = nil, math.huge
  for i, id in ipairs(pathIds) do
    local q = md.positions[id]
    if q then
      local d = (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2
      if d < bestD then best, bestD = i, d end
    end
  end
  if not best then return nil end
  local lim, dist = nil, -math.sqrt(bestD)
  for i = math.max(1, best - 1), #pathIds - 1 do   -- (from the edge the car may still be on)
    local a, b = pathIds[i], pathIds[i + 1]
    local e = md.graph[a] and md.graph[a][b]
    local v = e and tonumber(e.speedLimit)
    if v and v > 0 and v < 1000 then lim = math.min(lim or math.huge, v) end
    local qa, qb = md.positions[a], md.positions[b]
    if qa and qb then dist = dist + math.sqrt((qb.x - qa.x) ^ 2 + (qb.y - qa.y) ^ 2) end
    if dist > ahead then break end
  end
  return lim
end

local function releaseSpeed()
  if not spd.active then return end
  spd.active, spd.mode, spd.speed, spd.steps = false, nil, nil, nil
  -- back to what Autodrive itself uses; Keeps-my-settings' values (if any) win at the restore below
  local orig = ai._darksTweaksOrig
  if orig then orig.setSpeedMode('legal'); orig.setSpeed(nil); ai.stateChanged() end
end

local function updateSpeed(dt)
  if not speedActive() then releaseSpeed(); return end
  spd.sinceCheck = spd.sinceCheck + dt
  if spd.active and spd.sinceCheck < SPEED_EVERY then return end
  spd.sinceCheck = 0
  local c = dyn.cfg
  local risk = ai.extAggression or 0
  local steps = math.floor((risk - c.speedFrom) / 0.1 + 1e-6)
  local mode, speed, lim = 'legal', nil, nil
  if steps > 0 then
    local v = obj:getVelocity()
    local vv = v and v:length() or 0
    lim = limitAhead(math.max(LOOK_MIN_M, vv * vv / (2 * LOOK_DECEL) + 50))
    if lim then mode, speed = 'limit', lim * (1 + steps * c.speedStep) else steps = 0 end
  end
  local orig = ai._darksTweaksOrig
  local changed = mode ~= ai.speedMode or steps ~= spd.steps
  if changed or (speed and math.abs((ai.routeSpeed or 0) - speed) > 0.3) or (not speed and ai.routeSpeed) then
    orig.setSpeedMode(mode)
    orig.setSpeed(speed)
    if changed then ai.stateChanged() end
  end
  if steps ~= spd.steps then
    report('dynamicRisk', 'applied', steps > 0
      and string.format('Risk %.2f: speed x%.2f of the limit (%.0f km/h here)', risk, 1 + steps * c.speedStep, speed * 3.6)
      or string.format('Risk %.2f: legal speed', risk))
  end
  spd.active, spd.mode, spd.speed, spd.steps = true, mode, speed, steps
end

-- ---- what restarts should use --------------------------------------------------------------------

-- field -> { value = v } to use instead of Autodrive's, and the feature it comes from; nil = leave it
local function wanted(field)
  if field == 'extAggression' and dyn.cfg and dyn.running and dyn.current then
    return { value = dyn.current }, 'dynamicRisk'
  end
  if spd.active and speedActive() then
    if field == 'speedMode' then return { value = spd.mode }, 'dynamicRisk' end
    if field == 'routeSpeed' then return { value = spd.speed }, 'dynamicRisk' end
  end
  if features.keepAi and user[field] then return user[field], 'keepAi' end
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
      -- (Risk typed into the panel while Dynamic Risk runs is overwritten at its next change, not remembered)
      if quiet == 0 and not (field == 'extAggression' and dyn.cfg) then user[field] = { value = ai[field] } end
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

local function restore(why)
  local orig = ai._darksTweaksOrig
  local done = {}
  for name, field in pairs(SETTERS) do
    local w, feature = wanted(field)
    if w and ai[field] ~= w.value then
      orig[name](w.value)
      done[feature] = done[feature] or {}
      table.insert(done[feature], fmt(field, w.value))
    end
  end
  if not next(done) then return end
  ai.stateChanged()
  for feature, list in pairs(done) do
    table.sort(list)
    report(feature, 'applied', why .. ': put back ' .. table.concat(list, ', '))
  end
end

local function safeRestore(why)
  local ok, err = pcall(restore, why)
  if ok then reportAll('ok') else reportAll('error', 'restore failed: ' .. tostring(err)) end
end

-- ---- wrapping Autodrive --------------------------------------------------------------------------

local swapped = {}   -- feature -> what the last swap changed, for the panel

local function withOurValues(arg)
  if type(arg) ~= 'table' then return arg end
  local out = {}
  for k, v in pairs(arg) do out[k] = v end
  for field, key in pairs(ARGS) do
    local w, feature = wanted(field)
    if w and out[key] ~= w.value then
      out[key] = w.value
      swapped[feature] = swapped[feature] or {}
      table.insert(swapped[feature], fmt(field, w.value))
    end
  end
  return out
end

-- run Autodrive's function with the ai setters not recording, and (when swap) ai.driveUsingPath given our
-- values. Both are undone before returning, also when Autodrive's code throws.
local function quietly(swap, f, ...)
  quiet = quiet + 1
  local origDUP = swap and ai.driveUsingPath
  if origDUP then
    ai.driveUsingPath = function(arg, ...)
      local ok, swappedArg = pcall(withOurValues, arg)
      if not ok then
        reportAll('error', 'could not swap in values: ' .. tostring(swappedArg))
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

local WRAPPED = { 'drive', 'approach', 'stop', 'arrive' }

local function wrapAutodrive(ad)
  for _, name in ipairs(WRAPPED) do
    if type(ad[name]) ~= 'function' then
      return 'beamngEarth_autodrive.' .. name .. ' is missing (BeamNG.Earth changed)'
    end
  end
  local orig = rawget(ad, '_darksTweaksOrig')
  if not orig then
    orig = {}
    for _, name in ipairs(WRAPPED) do orig[name] = ad[name] end
    ad._darksTweaksOrig = orig
  end
  ad.drive = function(ids, ...)
    if type(ids) == 'table' then
      pathIds = {}
      for i, id in ipairs(ids) do pathIds[i] = id end
    end
    swapped = {}
    local action = quietly(true, orig.drive, ids, ...)
    driving = action == 'start' or action == 'extend' or action == 'keep'
    if action == 'start' then
      -- (Dynamic Risk's own value at each restart isn't news; only Keeps-my-settings reports its swaps)
      if swapped.keepAi then
        table.sort(swapped.keepAi)
        report('keepAi', 'applied', 'Autodrive restarted its route with your ' .. table.concat(swapped.keepAi, ', '))
      end
      safeRestore('Autodrive restarted its route')   -- (normally nothing left to do)
    end
    return action
  end
  ad.approach = function(...) return quietly(false, orig.approach, ...) end
  ad.stop = function(...) driving = false; return quietly(false, orig.stop, ...) end
  ad.arrive = function(...) driving = false; return quietly(false, orig.arrive, ...) end
end

local function unwrapAutodrive(ad)
  local orig = type(ad) == 'table' and rawget(ad, '_darksTweaksOrig')
  if not orig then return end
  for name, f in pairs(orig) do ad[name] = f end
  ad._darksTweaksOrig = nil
end

-- every frame: a cheap global lookup. Autodrive's extension loads lazily and can be reloaded.
local function ensureHooked()
  local ad = rawget(_G, 'beamngEarth_autodrive')
  if ad == hooked then return end
  hooked = ad
  if not ad then return end
  local err = wrapAutodrive(ad)
  if err then reportAll('inactive', err); return end
  reportAll('ok')
  driving = ai.mode == 'manual'   -- (we missed the drive() that loaded it; if the AI drives, that was Autodrive)
  if driving then
    updateDynamic(0)               -- (picks Dynamic Risk's first value before the restore uses it)
    safeRestore('Autodrive started')
  end
end

local function setHooks(on)
  if on and not hooksOn then
    local err = wrapSetters()
    if err then reportAll('inactive', err); return end
    hooksOn, hooked = true, nil
    ensureHooked()
  elseif not on and hooksOn then
    unwrapAutodrive(hooked)
    unwrapSetters()
    hooksOn, hooked, driving = nil, nil, nil
    spd.active = false
  end
end

-- ---- called from GE ------------------------------------------------------------------------------

local function configure(feature, cfg)
  local was = features[feature]
  features[feature] = cfg or nil
  if feature == 'dynamicRisk' then
    local key = cfg and configKey(cfg)
    if key ~= dyn.key then
      dyn.key, dyn.running = key, false   -- (a new config starts over with a fresh value)
      local ok, c = pcall(normalize, cfg or {})
      dyn.cfg = cfg and ok and c or nil
      if dyn.cfg then rngState = dyn.cfg.seed end
      if cfg and not ok then report(feature, 'error', 'bad settings: ' .. tostring(c)) end
    end
  end
  if feature == 'dynamicRisk' and not cfg and hooksOn then
    dyn.cfg = nil
    releaseSpeed()   -- (before the hooks may go: the per-frame update stops with them)
  end
  if cfg and not was then lastState[TWEAKS[feature]] = nil end   -- (a newly enabled tweak hears 'ok' again)
  setHooks(next(features) ~= nil)
  if cfg and not was and hooksOn then report(feature, 'ok') end
end

function M.configure(feature, cfg)
  if not TWEAKS[feature] then return end
  local ok, err = pcall(configure, feature, cfg)
  if not ok then report(feature, 'error', 'configure failed: ' .. tostring(err)) end
end

-- ---- extension hooks -----------------------------------------------------------------------------

function M.onExtensionUnloaded()
  setHooks(false)
end

function M.updateGFX(dt)
  if not hooksOn then return end
  if quiet ~= 0 then quiet = 0 end   -- (never stuck: a frame boundary is outside Autodrive's calls)
  local ok, err = pcall(ensureHooked)
  if not ok then reportAll('error', 'hook failed: ' .. tostring(err)) end
  ok, err = pcall(updateDynamic, dt)
  if not ok then
    dyn.running = false
    report('dynamicRisk', 'error', 'update failed: ' .. tostring(err))
  end
  ok, err = pcall(updateSpeed, dt)
  if not ok then
    spd.active = false
    report('dynamicRisk', 'error', 'speed update failed: ' .. tostring(err))
  end
end

return M

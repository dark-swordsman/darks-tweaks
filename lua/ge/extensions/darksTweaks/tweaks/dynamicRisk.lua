-- Dynamic Risk: while BeamNG.Earth's Autodrive drives the player's car, Risk wanders within a range: it holds a
-- value for a while, then eases to a new one. The work happens on the vehicle side
-- (lua/vehicle/extensions/darksTweaks/autodriveHooks.lua, feature 'dynamicRisk'); this half sends the settings.
--
-- Spec: docs/feature-specs/dynamic-risk.md.

local hooks = require('darksTweaks/lib/autodriveHooks')

local M = {
  id = 'dynamicRisk',
  name = 'Dynamic Risk',
  description = "While BeamNG.Earth's Autodrive drives, Risk changes now and then within a range: it holds a value, "
    .. 'then eases to a new one (at most one change every 2 s). Lean sets where it sits on average, from 0 (min) '
    .. 'to 1 (max). Autodrive restarts use the current value. Hooks (vehicle Lua) beamngEarth_autodrive.drive / '
    .. '.approach / .stop / .arrive and ai.driveUsingPath while drive runs; sets Risk with ai.setAggression. '
    .. 'Speed follows Risk: up to the threshold the legal limit; each full 0.1 above it adds a step over the lowest '
    .. 'limit ahead (ai.setSpeedMode(\'limit\') + ai.setSpeed, from mapmgr.mapData edge speedLimit).',
  defaultEnabled = false,
  settings = {
    { key = 'min',     label = 'Min Risk',      min = 0.2, max = 2,   step = 0.05, default = 0.3 },
    { key = 'max',     label = 'Max Risk',      min = 0.2, max = 2,   step = 0.05, default = 0.7 },
    { key = 'holdMin', label = 'Hold at least', min = 5,   max = 600, step = 5,    default = 20, unit = 's' },
    { key = 'holdMax', label = 'Hold at most',  min = 5,   max = 600, step = 5,    default = 40, unit = 's' },
    { key = 'stepPct', label = 'Largest step',  min = 1,   max = 100, step = 1,    default = 20, unit = '% of range' },
    { key = 'lean',    label = 'Lean',          min = 0.05, max = 0.95, step = 0.05, default = 0.35 },
    { key = 'ease',    label = 'Ease',          min = 0,   max = 30,  step = 0.5,  default = 3, unit = 's' },
    { key = 'speedFrom',    label = 'Legal speed up to Risk', min = 0.2, max = 2, step = 0.05, default = 0.5 },
    { key = 'speedStepPct', label = 'Speed per +0.1 Risk',    min = 0, max = 100, step = 5, default = 20,
      unit = '% over limit (0 = off)' },
  },
}

local SEND_S = 1
local sendIn = 0
local seed = math.random(1, 2147483646)   -- (one per GE session: a changed seed would restart the sequence)

local function config(ctx)
  local c = { seed = seed }
  for k, v in pairs(ctx.settings) do c[k] = v end
  return c
end

M.check = hooks.check

function M.install(ctx)
  sendIn = SEND_S
  hooks.send('dynamicRisk', config(ctx))
end

function M.update(ctx, dt)
  sendIn = sendIn - dt
  if sendIn > 0 then return end
  sendIn = SEND_S
  hooks.send('dynamicRisk', config(ctx))
end

function M.onSettings(ctx)
  sendIn = SEND_S
  hooks.send('dynamicRisk', config(ctx))
end

function M.uninstall(ctx)
  hooks.off('dynamicRisk')
end

return M

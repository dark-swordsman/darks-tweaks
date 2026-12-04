-- Autodrive keeps my AI settings.
--
-- BeamNG.Earth's Autodrive restarts the stock AI (ai.driveUsingPath) whenever its route changes in a way it can't
-- append to, which happens every few seconds while tiles stream in. Each restart sets Risk 0.3 and the legal speed.
-- The vehicle side (lua/vehicle/extensions/darksTweaks/autodriveHooks.lua, feature 'keepAi') remembers the Risk /
-- route speed / speed mode the user set and swaps them into each restart's ai.driveUsingPath arguments.
--
-- Spec: docs/feature-specs/initial-setup.md § 3.

local hooks = require('darksTweaks/lib/autodriveHooks')

local M = {
  id = 'autodriveKeepsAi',
  name = 'Autodrive keeps my AI settings',
  description = "Keeps the AI panel's Risk, route speed and speed mode when BeamNG.Earth's Autodrive restarts "
    .. 'its route: the restart gets your values instead of Risk 0.3 / legal speed. Hooks (vehicle Lua) '
    .. 'beamngEarth_autodrive.drive / .approach / .stop / .arrive, ai.driveUsingPath while drive runs, and '
    .. 'ai.setAggression / ai.setSpeed / ai.setSpeedMode to learn what you set. Only values you changed are used. '
    .. 'With Dynamic Risk on, Risk comes from Dynamic Risk.',
}

local SEND_S = 1
local sendIn = 0

M.check = hooks.check

function M.install(ctx)
  sendIn = SEND_S
  hooks.send('keepAi', true)
end

function M.update(ctx, dt)
  sendIn = sendIn - dt
  if sendIn > 0 then return end
  sendIn = SEND_S
  hooks.send('keepAi', true)
end

function M.uninstall(ctx)
  hooks.off('keepAi')
end

return M

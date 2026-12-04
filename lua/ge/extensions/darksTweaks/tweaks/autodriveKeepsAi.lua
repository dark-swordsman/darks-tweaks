-- Autodrive keeps my AI settings.
--
-- BeamNG.Earth's Autodrive restarts the stock AI (ai.driveUsingPath) whenever its route changes in a way it can't
-- append to, which happens every few seconds while tiles stream in. Each restart sets Risk 0.3 and the legal speed.
-- The vehicle-side half (lua/vehicle/extensions/darksTweaks/keepAi.lua) remembers the Risk / route speed / speed
-- mode the user set and swaps them into each restart's ai.driveUsingPath arguments. This half loads it into the player's vehicle.
--
-- Spec: docs/feature-specs/initial-setup.md § 3.

local M = {
  id = 'autodriveKeepsAi',
  name = 'Autodrive keeps my AI settings',
  description = "Keeps the AI panel's Risk, route speed and speed mode when BeamNG.Earth's Autodrive restarts "
    .. 'its route: the restart gets your values instead of Risk 0.3 / legal speed. Hooks (vehicle Lua) '
    .. 'beamngEarth_autodrive.drive and .approach, ai.driveUsingPath while drive runs, and ai.setAggression / '
    .. 'ai.setSpeed / ai.setSpeedMode to learn what you set. Only values you changed are used.',
}

local VEH_EXT = 'darksTweaks_keepAi'
local ENSURE_S = 1        -- how often the player's vehicle is checked for the vehicle-side hook

local loadedInto = {}     -- vehicle id -> true, to unload on uninstall
local ensureIn = 0

function M.check()
  if not rawget(_G, 'beamngEarth_core') then return 'BeamNG.Earth is not loaded' end
  return nil
end

local function ensure()
  local veh = getPlayerVehicle(0)
  if not veh then return end
  -- (a no-op when it is already loaded; a vehicle Lua reload or a new vehicle needs it again)
  veh:queueLuaCommand('if not ' .. VEH_EXT .. ' then extensions.load("' .. VEH_EXT .. '") end')
  loadedInto[veh:getID()] = true
end

function M.install(ctx)
  ensureIn = 0
  ensure()
end

function M.update(ctx, dt)
  ensureIn = ensureIn - dt
  if ensureIn > 0 then return end
  ensureIn = ENSURE_S
  ensure()
end

function M.uninstall(ctx)
  for id in pairs(loadedInto) do
    local veh = getObjectByID(id)
    if veh then veh:queueLuaCommand('if ' .. VEH_EXT .. ' then extensions.unload("' .. VEH_EXT .. '") end') end
  end
  loadedInto = {}
end

return M

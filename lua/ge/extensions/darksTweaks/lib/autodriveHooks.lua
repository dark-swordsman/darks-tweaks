-- Shared by the tweaks that change BeamNG.Earth's Autodrive: puts the vehicle-side extension
-- (lua/vehicle/extensions/darksTweaks/autodriveHooks.lua) into the player's vehicle and switches a feature there.
-- Each tweak calls send() about once a second (cheap and idempotent: a vehicle Lua reload or a vehicle switch
-- needs it again) and off() when uninstalled.

local M = {}

local VEH_EXT = 'darksTweaks_autodriveHooks'
local loadedInto = {}     -- vehicle id -> true

function M.check()
  if not rawget(_G, 'beamngEarth_core') then return 'BeamNG.Earth is not loaded' end
  return nil
end

-- cfg: a plain table (sent as a Lua literal) or true
function M.send(feature, cfg)
  local veh = getPlayerVehicle(0)
  if not veh then return end
  veh:queueLuaCommand(string.format('if not %s then extensions.load(%q) end; if %s then %s.configure(%q, %s) end',
    VEH_EXT, VEH_EXT, VEH_EXT, VEH_EXT, feature, serialize(cfg)))
  loadedInto[veh:getID()] = true
end

function M.off(feature)
  for id in pairs(loadedInto) do
    local veh = getObjectByID(id)
    if veh then
      veh:queueLuaCommand(string.format('if %s then %s.configure(%q, nil) end', VEH_EXT, VEH_EXT, feature))
    else
      loadedInto[id] = nil
    end
  end
end

return M

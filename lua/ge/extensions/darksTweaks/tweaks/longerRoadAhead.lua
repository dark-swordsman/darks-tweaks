-- Longer road ahead: keep more of the road network loaded past the edge of the ground, so Autodrive's AI doesn't
-- brake for the end of its path every few hundred metres.
--
-- Why it brakes: Autodrive gives the AI only the route inside BeamNG.Earth's road graph, which is clipped to the
-- loaded ground block (~450 m, nodes EDGE_M = 60 m inside it; re-clipped every 150 m). The stock AI plans to stop at
-- the end of its path (ai.lua: the last plan node gets `manSpeed or 0`), so once the path left is shorter than its
-- braking distance it slows, until Autodrive extends or restarts the path.
--
-- How: BeamNG.Earth already has the knob, off by default for performance (navgraph.lua): HALO_M keeps every road's
-- nodes that far past the ground box, FAST_HALO_M only fast roads' (FAST_HALO_MS, 55 mph+). They are for route
-- planning only: the road cuts and the traffic guard stay at the ground box. This tweak sets them, and puts back
-- BeamNG.Earth's values when turned off. Both are read at every graph build, so a change shows after the next
-- re-clip.
--
-- Cost: BeamNG.Earth measured ~4 fps with traffic for FAST_HALO_M = 650 (the traffic AI plans on a bigger graph).

local M = {
  id = 'longerRoadAhead',
  name = 'Longer road ahead',
  description = "Keeps more road loaded past the edge of the ground, so Autodrive's AI doesn't slow down for the "
    .. 'end of its path every few hundred metres. Sets BeamNG.Earth navgraph.HALO_M (all roads) and '
    .. 'navgraph.FAST_HALO_M (roads 55 mph and up); restores them when off. Applies from the next road rebuild '
    .. '(within ~150 m). Costs some fps with traffic on (bigger graph for the AI).',
  defaultEnabled = false,
  settings = {
    { key = 'halo',     label = 'All roads',  min = 0, max = 650, step = 25, default = 150, unit = 'm past ground' },
    { key = 'fastHalo', label = 'Fast roads', min = 0, max = 650, step = 25, default = 400, unit = 'm past ground' },
  },
}

local MOD = 'beamngEarth/navgraph'
local REASSERT_S = 2

local nav            -- the navgraph module we changed
local orig           -- its values before we changed them: { HALO_M, FAST_HALO_M }
local ours           -- what we set: { HALO_M, FAST_HALO_M }
local reassertIn = 0

-- BeamNG.Earth's loaded module, never loading it ourselves
local function navgraph()
  local m = package.loaded[MOD]
  return type(m) == 'table' and m or nil
end

function M.check()
  if not rawget(_G, 'beamngEarth_core') then return 'BeamNG.Earth is not loaded' end
  local m = navgraph()
  if not m then return 'BeamNG.Earth navgraph not loaded yet' end
  if type(m.HALO_M) ~= 'number' or type(m.FAST_HALO_M) ~= 'number' or type(m.toNodes) ~= 'function' then
    return 'navgraph.HALO_M / FAST_HALO_M / toNodes missing (BeamNG.Earth changed)'
  end
  return nil
end

local function restore()
  -- (only if they're still ours: someone else may have changed them since)
  if nav and orig and ours and nav.HALO_M == ours[1] and nav.FAST_HALO_M == ours[2] then
    nav.HALO_M, nav.FAST_HALO_M = orig[1], orig[2]
  end
  nav, orig, ours = nil, nil, nil
end

local function apply(ctx, announce)
  local m = navgraph()
  if not m then return end      -- (gone: check() notices and the core uninstalls us)
  if m ~= nav then             -- first time, or BeamNG.Earth's code was reloaded (a new module table)
    nav, orig = m, { m.HALO_M, m.FAST_HALO_M }
    ours = nil
  end
  local want = { ctx.settings.halo, ctx.settings.fastHalo }
  if ours and nav.HALO_M == want[1] and nav.FAST_HALO_M == want[2] then return end
  if ours and (nav.HALO_M ~= ours[1] or nav.FAST_HALO_M ~= ours[2]) then
    ctx.log(string.format('navgraph halo changed by someone else (%s / %s); setting ours again',
      tostring(nav.HALO_M), tostring(nav.FAST_HALO_M)))
  end
  nav.HALO_M, nav.FAST_HALO_M = want[1], want[2]
  ours = want
  if announce ~= false then
    ctx.applied(string.format('road kept %d m past the ground (fast roads %d m); shows after the next road rebuild',
      want[1], want[2]))
  end
end

function M.install(ctx)
  reassertIn = REASSERT_S
  apply(ctx)
end

function M.update(ctx, dt)
  reassertIn = reassertIn - dt
  if reassertIn > 0 then return end
  reassertIn = REASSERT_S
  apply(ctx, false)
end

function M.onSettings(ctx)
  apply(ctx)
end

function M.uninstall(ctx)
  restore()
end

return M

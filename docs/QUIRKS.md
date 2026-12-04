# Quirks and findings

Things about BeamNG.drive, its Lua/UI, and BeamNG.Earth that aren't obvious. Add to this as you go; date entries.

## BeamNG.Earth

- (2026-12-04) The launcher copies its mod into `mods/unpacked/beamng_earth/` on every start: any edit there is lost. Fix things from a separate mod instead.
- (2026-12-04) Autodrive re-sends `ai.driveUsingPath` with fixed Risk 0.3 and legal speed whenever its path changes incompatibly (often, as the road graph rebuilds while tiles stream). See `docs/feature-specs/initial-setup.md` § 3.
- (2026-12-04) The vehicle extension `beamngEarth_autodrive` is loaded lazily by gps.lua's command string, not at spawn.
- (2026-12-04) Add-ons page: installs the newest non-prerelease GitHub release that has the asset; refuses files without GitHub's SHA-256 digest; game folders must be at the zip's top.

## BeamNG.drive

- (2026-12-04) Vehicle AI state lives on the `ai` module table: `ai.extAggression` (Risk), `ai.routeSpeed` (m/s), `ai.speedMode` (`set|limit|legal|off|nil`). `ai.stateChanged()` pushes `AIStateChange` to the UI (only while a player is seated).
- (2026-12-04) `extensions.load` of an already-loaded extension does nothing; reloading needs an unload first.
- (2026-12-04) A UI app frame (`.ui-app-host`) clips its content; set `overflow: visible` on it if the app grows.

## Found while building the first tweak (2026-12-04)

- `ai.driveUsingPath` sets speed, speed mode and Risk through `ai.lua`'s *local* functions, not `ai.setSpeed` etc. So wrapping `ai.setSpeed` / `ai.setSpeedMode` / `ai.setAggression` on the `ai` table catches only outside callers (the AI panel, other mods), which is how keepAi tells the user's values from Autodrive's.
- The AI panel's speed mode "Off" sends `ai.setSpeedMode("null")` (the string), which the game turns into `nil`. `nil` is a real user choice, so store it boxed.
- gps.lua's command string loads `beamngEarth_autodrive` and calls `drive()` in the same queued command, so a hook installed on a later frame always misses the first `start`.
- Vehicle extensions are globals in the vehicle VM (`beamngEarth_autodrive`), so `rawget(_G, name)` each frame is a cheap way to notice one loading or reloading.
- UI apps with clickable controls set `"interactive": "required"` or `"yes"` in `app.json` (the game's AIControl uses `required`; BeamNG.Earth's display-only apps use `no`). Unverified what `no` does to clicks.
- `ai.driveUsingPath` applies `routeSpeed`, `routeSpeedMode` and `aggression` from its argument table every time (a missing speed or mode sets `nil`; a missing aggression keeps the current one). To change what a caller's restart uses, swap the arguments rather than fixing the fields afterwards: no frame or `AIStateChange` with the caller's values.
- (2026-12-04) The game's GE Lua seeds `math.random` (`ge/main.lua`); no Lua file in `lua/vehicle/` or `lua/common/` does. Don't count on vehicle-side `math.random` differing between sessions: seed your own generator from GE.
- (2026-12-04) `ai.setAggression` (`setAggressionExternal`) calls `stateChanged()` itself, so each Risk change pushes `AIStateChange` to the AI panel. Rate-limit anything that changes Risk continuously.
- (2026-12-04) Text/number inputs in a UI app don't get keystrokes (the game keeps them) unless the app calls `setCEFTyping(true)` on focus and `setCEFTyping(false)` on blur, like the game's own inputs do (`ui/lib/int/beamng-core.js` `bngLinkInput`). The game sends `CEFTypingLostFocus` when it takes the keyboard back. `setCEFTyping` is an engine function, not in any Lua file.
- (2026-12-04) BeamNG's file system lowercases names it writes: `jsonWriteFile('/settings/darksTweaks.json')` creates `settings/darkstweaks.json`. Reading back with the same mixed-case path works.
- (2026-12-04) The mod manager mounts every `*.zip` anywhere under `mods/` as its own mod, including inside an unpacked mod's folder. A release zip left in the dev repo (linked into `mods/unpacked/`) got mounted, and its older files shadowed the live ones: the panel lost its settings and a tweak got `ctx.settings == nil`. Build release zips outside the repo. Watch the log for unexpected `mountEntry` lines.
- (2026-12-04) The stock AI plans to stop at the end of its path: `ai.lua` gives the last plan node `manSpeed or 0` when the route has no next node (lines ~2856 and ~3751). Autodrive's path ends where BeamNG.Earth's road graph ends (the ground block, ~450 m, nodes 60 m inside it), so the AI slows whenever the path left is shorter than its braking distance, until Autodrive extends it. BeamNG.Earth's `navgraph.HALO_M` / `FAST_HALO_M` (off by default) keep nodes past the block for planning; they're read at every graph build (`toNodes`).

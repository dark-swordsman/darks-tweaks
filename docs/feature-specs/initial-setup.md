# darks-tweaks: spec

Status: framework, panel and first tweak built, untested in game (2026-12-04). The restore rule chosen for § 3 is written at the top of `lua/vehicle/extensions/darksTweaks/autodriveHooks.lua`.

## What it is

A BeamNG.drive mod, installed beside [BeamNG.Earth](https://github.com/TecnaGamer/BeamNG.Earth), that holds small fixes ("tweaks") for things in BeamNG.Earth or the game that dark wants to behave differently. It ships as a normal mod zip, so BeamNG.Earth's launcher (which overwrites its own `mods/unpacked/beamng_earth/` on every start) never touches it. Later it can be installed through BeamNG.Earth's Add-ons page ("Add from GitHub").

Target versions when written: BeamNG.drive 0.40.6 (native Linux build), BeamNG.Earth 1.10.1-beta.

## Parts

### 1. Tweak framework (GE Lua)

- One GE extension loads every tweak from `lua/ge/extensions/darksTweaks/tweaks/`.
- Each tweak is a module with: `id`, `name`, `description`, `install()` / `uninstall()`, an `enabled` flag (saved), and a status the panel shows.
- Every tweak call runs in `pcall`. A failure marks that tweak `error` with the message and time; the other tweaks keep working.
- Before hooking, a tweak checks that its target (a BeamNG.Earth function, a game API) still exists. If it doesn't, the status is `inactive: target changed` with a clear message, never a silent no-op.
- Status per tweak: `ok` / `inactive` / `error` / `disabled`, last error, a short "last applied" line (what it did, when).
- Settings saved under `/settings/darksTweaks.json` in the user folder.
- Load like BeamNG.Earth does: a `scripts/darks_tweaks/modScript.lua` with `setExtensionUnloadMode('darksTweaks_core', 'manual')` (see BeamNG.Earth's `scripts/beamng_earth/modScript.lua`).

### 2. Debug panel (UI app)

- A UI app (`ui/modules/apps/DarksTweaks/`), added once through the game's UI apps editor.
- Collapsed: one small button. Expanded: one page per tweak (tabs or a list) showing on/off, status, last error, last applied, and the tweak's own settings.
- Talks to the GE side with `bngApi.engineLua(...)` and gets state back through a `guihooks.trigger('DarksTweaksState', ...)` event. Re-announce itself every few seconds, since a Lua reload forgets it (BeamNG.Earth's `BeamNGEarthStatus/app.js` does the same).
- Template to copy: BeamNG.Earth's `ui/modules/apps/BeamNGEarthStatus/` (Angular directive + `app.json`).

### 3. First tweak: "Autodrive keeps my AI settings"

**Problem.** With BeamNG.Earth's Autodrive on (M map), the AI panel's Risk, route speed and speed mode snap back every few seconds to Risk 0.3 and the legal speed.

**Cause.** `lua/ge/extensions/beamngEarth/gps.lua` checks every second (`CHECK_S`). Whenever the path isn't a clean extension of the last one (the vehicle's road graph rebuilt as tiles stream in, a reroute, a stall or no-progress recovery, `force`), it queues `gps.aiCommand(ids)` to the player's vehicle. That runs the vehicle extension `lua/vehicle/extensions/beamngEarth/autodrive.lua` → `M.drive(ids, version, force, speed, aggression)`, which calls:

```lua
ai.driveUsingPath({ wpTargetList = ids, driveInLane = 'on', avoidCars = 'on', aggression = aggression,
  routeSpeedMode = speed and 'set' or 'legal', routeSpeed = speed })
```

`aggression` defaults to `gps.AUTO_AGGRESSION = 0.3`; `speed` is `gps.speedOverride` (tests only, m/s, normally nil). `driveUsingPath` in the game's `lua/vehicle/ai.lua` calls `setSpeed`, `setSpeedMode` and `setAggressionExternal`, overwriting the user's values.

**Scope (dark, 2026-12-04).** Keep only: **Risk**, **route speed value**, **route speed mode**. Not AI mode, not In Lane or Awareness.

**Fix.** Vehicle-side hook: wrap `beamngEarth_autodrive.drive`. Before calling the original, read the current values; after it returns `'start'` (a fresh `driveUsingPath`), put them back:

- Risk: `ai.extAggression` (the panel sets it with `ai.setAggression(v)`; `driveUsingPath` sets it with `setAggressionExternal(arg.aggression)`).
- Route speed: `ai.routeSpeed` (m/s; panel: `ai.setSpeed(siSpeed)`).
- Speed mode: `ai.speedMode` (`'set' | 'limit' | 'legal' | 'off'` or nil; panel: `ai.setSpeedMode(mode)`).
- Then `ai.stateChanged()` so the panel shows them.

Only restore values the user set (track what the panel last set rather than blindly copying whatever is current, or the first restore copies Autodrive's own 0.3). Simplest: remember the values that were current before Autodrive's first `start`, and update them whenever they change other than through `drive`. Decide the exact rule while building; keep it in the tweak's notes.

The vehicle extension is loaded lazily by gps.lua (`extensions.load("beamngEarth_autodrive")`), so the hook must be installed after it loads: e.g. the GE side queues the wrapper into the player vehicle on vehicle switch/spawn and whenever Autodrive is turned on (`gps.autodrive()` true), and the wrapper is idempotent. Vehicle Lua reloads (Ctrl+R, respawn) drop it.

Note: `autodrive.approach()` sets `ai.setSpeedMode('limit')` near the destination when a speed was given; leave that alone.

The game's AI panel is `ui/modules/apps/AIControl/app.vue` in the game folder (speed mode options: set / legal / limit; Off = nil).

## Development workflow

- Repo: git@github.com:dark-swordsman/darks-tweaks.git (SHA-256 object format).
- The repo root is the mod root (`lua/`, `scripts/`, `ui/` at the top), so the release zip is just those folders.
- Dev: link or copy the repo into `<user folder>/mods/unpacked/darks_tweaks/` (`<user folder>`: BeamNG's user folder). A symlink works; the game follows it. Reload: Ctrl+L (GE Lua), Ctrl+R (vehicle Lua), UI reload for the app.
- No dev builds. Releases come when features land or bugs are fixed: tag `vX.Y.Z` on `main`, attach `darks-tweaks.zip` (fixed name, game folders at the zip's top, no wrapping folder).
- BeamNG.Earth's Add-ons page installs the newest non-prerelease release that has the asset, verified against GitHub's SHA-256 digest. Don't have the dev folder and the installed zip active at once.
- Game logs: `<user folder>/beamng.log`. Log lines prefixed `darksTweaks`.

## Later

- More tweaks as they come up, each its own module and panel page.
- Optional: an `beamngEarth_addon.json` (options on BeamNG.Earth's Add-ons page) if that's ever more useful than the panel. BeamNG.Earth's add-on docs: `docs/ADDONS.md` in its repo.

# Rules for agents

## Before you start

- Read `docs/QUIRKS.md` before touching game or BeamNG.Earth code.
- Specs live in `docs/feature-specs/`, one per feature, and only when a feature needs one. Most tweaks are small enough that a clear description in the tweak module is the spec. `initial-setup.md` describes the framework and panel.
- Read the code you're about to hook before writing the hook. Reference copies: BeamNG.Earth at `<user folder>/mods/unpacked/beamng_earth/`, the game's `lua/` and `ui/` in `<game>` (the install folder). `<user folder>` is BeamNG's user folder (`mods/`, `settings/`, `beamng.log`). Read, never write. The actual paths on a given machine are in `CLAUDE.local.md` when it exists.

## How tweaks are built

- The repo root is the mod root: only game folders (`lua/`, `scripts/`, `ui/`, …) ship. Docs and tools stay out of the release zip.
- One tweak, one module in `lua/ge/extensions/darksTweaks/tweaks/`. It registers itself with the framework; nothing else needs editing to add one.
- Fail loudly, not silently. Every tweak call runs in `pcall`; a tweak checks its hook target exists before hooking and reports `inactive` with a reason if it doesn't. A broken tweak shows an error in the panel and never breaks the others.
- Hook, don't edit. Never change BeamNG.Earth's or the game's files. Their internals are not a stable API: name the exact functions you hook in the tweak's description, and undo hooks cleanly when the tweak is turned off.
- Change only what the user asked for. When restoring or overriding a value, restore what the user actually set, not whatever happens to be current.
- Keep it small. Prefer the simplest hook that works; don't add settings, options or abstractions until a second tweak needs them.

## Knowledge

- Keep personal information out of tracked files: no absolute paths from your machine, names, emails or machine details. Use `<game>` / `<user folder>`; machine-specific notes go in the gitignored `CLAUDE.local.md`.
- When you learn something non-obvious about BeamNG, its Lua/UI, or BeamNG.Earth, add a dated line to `docs/QUIRKS.md`.
- Comments explain why, especially where behavior depends on someone else's code.

## Testing and releases

- Testing happens in game, by dark. Say exactly what to do and what they should see, and what to look for in `<user folder>/beamng.log` (lines prefixed `darksTweaks`).
- No dev builds or pre-releases. Commit after each logical unit of work that works (a tweak, a fix, a docs pass), without waiting to be asked; push and release only when dark says so.
- Release with `tools/release.sh X.Y.Z` (try `--dry-run` first): it checks syntax and personal info, builds `darks-tweaks.zip` from the game folders, tags `vX.Y.Z` and publishes the GitHub release.

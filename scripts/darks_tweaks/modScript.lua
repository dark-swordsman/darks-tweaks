-- Run by the game's mod manager once the mod is mounted. 'manual' keeps darksTweaks_core loaded across level
-- changes; the mod manager loads every 'manual' extension right after the modScripts (same as BeamNG.Earth's
-- scripts/beamng_earth/modScript.lua).
setExtensionUnloadMode('darksTweaks_core', 'manual')

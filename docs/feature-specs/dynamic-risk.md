# Dynamic Risk

Status: agreed with dark 2026-12-04, building.

## What it does

While BeamNG.Earth's Autodrive drives the player's car, the AI's Risk wanders within a range instead of staying fixed: it holds a value for a while, then eases to a new one. It's mostly calm, with occasional livelier spells.

Autodrive only. It does nothing when the AI is driving for any other reason, while Autodrive is off, or after the user switches the AI off in the AI panel (`ai.mode ~= 'manual'`).

## Settings (defaults)

| Setting | Default | Meaning |
|---|---|---|
| Min Risk | 0.3 | Lowest value. |
| Max Risk | 0.7 | Highest value. Above ~1.0 Risk barely changes anything: most of `ai.lua` caps it at the tyres' grip (`min(aggression, staticFrictionCoef)`). |
| Hold min / max | 20 / 40 s | How long a value is held before picking the next one (random in between). |
| Largest step | 20 % | The most one change can move, as a share of the range (0.08 with the defaults). |
| Lean | 0.35 | Where it sits on average, from 0 (always at min) to 1 (always at max). |
| Ease | 3 s | Time to move to a new value. |
| Legal speed up to Risk | 0.5 | At or below this, speed mode is the stock `legal`. |
| Speed per +0.1 Risk | 20 % | Each full 0.1 of Risk above the threshold adds this over the speed limit (0.6 → ×1.2, 0.7 → ×1.4). 0 turns speed-from-Risk off. |

## Behaviour

- **Picking a value.** Draw a candidate `x = min + (max - min) * u^k` with `u` uniform in [0, 1) and `k = 1/lean - 1`, so the average of `x` is `lean` of the way up the range. Move from the current value towards `x` by at most the largest step. The first value after Autodrive starts is a fresh candidate with no step limit.
- **Easing.** Smoothstep from the old value to the new one over the ease time. Apply to the AI **at most once every 2 s** (dark: every `ai.setAggression` pushes `AIStateChange` to the AI panel, so per-frame changes would spam it). The last apply lands exactly on the target. With a 3 s ease, that's one intermediate value at 2 s and the target at 4 s.
- **Restarts.** Autodrive's route restarts (`ai.driveUsingPath`) use the current dynamic value, the same way "Autodrive keeps my AI settings" swaps in the user's values. With both tweaks on, Dynamic Risk decides Risk and Keeps-my-settings still handles route speed and speed mode.
- **The AI panel's Risk field** shows the dynamic value. Typing a value there is overwritten at the next change. Not recorded as the user's Risk while Dynamic Risk is on.
- **Panel card:** the last change, e.g. "Risk → 0.48 over 3 s, then hold 63 s".

## Structure

Both Autodrive tweaks share one vehicle-side extension, `darksTweaks_autodriveHooks` (replacing `darksTweaks_keepAi`). It wraps `beamngEarth_autodrive.drive / .approach / .stop / .arrive`, `ai.driveUsingPath` while `drive` runs, and the panel's three `ai` setters. Each GE tweak turns its feature on or off with `darksTweaks_autodriveHooks.configure(feature, config | nil)`. The hooks are in place only while at least one feature is on.

The panel gets per-tweak settings: a tweak lists its settings (`key`, `label`, `min`, `max`, `step`, `default`), the core clamps and saves them, and the panel shows number fields.

## Speed from Risk (added 2026-12-04)

dark: "change route speed based on current risk, very basically: every 0.1 step is an extra multiple, where 0.5 or lower is basically just the current speed limit". Even steps were chosen over dark's loose example (1.2x, 1.5x); the step is a setting.

- Risk at or below the threshold: `ai.setSpeedMode('legal')`, no route speed (the stock AI follows each road's limit and slows ahead of lower ones).
- Above: `steps = floor((Risk - threshold) / 0.1)`, mode `limit`, `routeSpeed = (1 + steps x step%) x` the lowest edge `speedLimit` (vehicle `mapmgr.mapData.graph`) along Autodrive's path from the car to `max(150 m, v^2 / (2 x 3 m/s^2) + 50 m)` ahead. The stock `limit` mode caps at one number, so the lowest limit ahead stands in for `legal`'s slowing before a lower-limit road.
- Rechecked every 1 s. `ai.setSpeed` / `setSpeedMode` don't notify the AI panel; `ai.stateChanged()` only when the mode or step changes.
- No known limit ahead: `legal`.
- Restarts use the current mode and speed (like Risk). Turning it off (0 %, or Dynamic Risk off) puts back `legal` with no route speed, what Autodrive itself uses; with Keeps-my-settings on, its values return at the next restart.

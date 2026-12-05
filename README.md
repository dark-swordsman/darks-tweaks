# darks-tweaks

Small fixes for [BeamNG.drive](https://www.beamng.com/) with [BeamNG.Earth](https://github.com/TecnaGamer/BeamNG.Earth). Each fix is a "tweak" you can turn on or off from a small in-game panel, which also shows whether each tweak is working.

It's a separate mod, so BeamNG.Earth's updates don't overwrite it.

## Tweaks

### Autodrive keeps my AI settings

BeamNG.Earth's Autodrive restarts the AI's route every few seconds while the map loads, and each restart resets the AI panel's **Risk** to 0.3 and the speed to the legal limit. With this tweak on, each restart uses the Risk, route speed and speed mode you set in the AI panel instead.

Only values you've changed are kept. Anything you never touched stays as Autodrive sets it.

### Dynamic Risk

Off by default. While Autodrive drives, Risk changes now and then instead of staying fixed: it holds a value for a while, then eases to a new one. Mostly calm, with occasional livelier spells. Settings in the panel:

| Setting | Default | |
|---|---|---|
| Min / Max Risk | 0.3 / 0.7 | The range. Above about 1.0 Risk makes little difference. |
| Hold at least / at most | 20 / 40 s | How long each value lasts. |
| Largest step | 20 % of range | How far one change can go. |
| Lean | 0.35 | Where it sits on average: 0 = at min, 1 = at max. |
| Ease | 3 s | How long a change takes. |
| Legal speed up to Risk | 0.5 | At or below this Risk, the AI drives at the speed limit. |
| Speed per +0.1 Risk | 20 % | Each full 0.1 of Risk above that adds this much over the limit: 0.6 → 1.2×, 0.7 → 1.4×. 0 turns it off. |

While it's on, Risk typed into the AI panel is replaced at the next change. Above the threshold the speed is a multiple of the lowest limit coming up, so it still slows down before entering a town. With "Autodrive keeps my AI settings" also on, Dynamic Risk decides Risk (and the speed, while speed-from-Risk is on); the other tweak keeps your speed settings otherwise.

### Longer road ahead

Off by default. Autodrive's AI only knows the road network BeamNG.Earth has loaded around you, and it slows down as it nears the end of what it knows, then speeds up again when more loads. This keeps more road loaded past the edge of the ground (150 m for all roads, 400 m for fast roads by default, both adjustable), so the AI sees further ahead. It takes effect within about 150 m of driving. It can cost a few fps with traffic on.

## The panel

Add **Dark's Tweaks** in the game's UI apps editor. It shows as a small button with a coloured dot:

- **green**: every enabled tweak is working
- **yellow**: a tweak is inactive, usually because something it needs is missing (e.g. BeamNG.Earth isn't loaded)
- **red**: a tweak hit an error
- **grey**: all tweaks are off

Click it to open one card per tweak, with an on/off switch, its status, the last thing it did, the last error and any settings. Your choices are saved.

## Install

Either:

- paste `dark-swordsman/darks-tweaks` into BeamNG.Earth's Add-ons page → Add from GitHub, or
- download `darks-tweaks.zip` from [Releases](https://github.com/dark-swordsman/darks-tweaks/releases) into your BeamNG `mods` folder.

Then add the Dark's Tweaks app in the UI apps editor.

Requires BeamNG.Earth. Built against BeamNG.drive 0.40.6 and BeamNG.Earth 1.10.1-beta. Tweaks hook BeamNG.Earth's internals, so a BeamNG.Earth update can break one; if that happens, the panel shows the tweak as inactive or errored and the other tweaks keep working.

## Problems

Open an issue with what you did and what you saw. Lines starting with `darksTweaks` in `beamng.log` (in BeamNG's user folder) help.

## Development

See [AGENTS.md](AGENTS.md), [docs/QUIRKS.md](docs/QUIRKS.md) and [docs/feature-specs/](docs/feature-specs/).

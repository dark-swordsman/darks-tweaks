# darks-tweaks

Small fixes for [BeamNG.drive](https://www.beamng.com/) with [BeamNG.Earth](https://github.com/TecnaGamer/BeamNG.Earth). Each fix is a "tweak" you can turn on or off from a small in-game panel, which also shows whether each tweak is working.

It's a separate mod, so BeamNG.Earth's updates don't overwrite it.

## Tweaks

### Autodrive keeps my AI settings

BeamNG.Earth's Autodrive restarts the AI's route every few seconds while the map loads, and each restart resets the AI panel's **Risk** to 0.3 and the speed to the legal limit. With this tweak on, each restart uses the Risk, route speed and speed mode you set in the AI panel instead.

Only values you've changed are kept. Anything you never touched stays as Autodrive sets it.

## The panel

Add **Dark's Tweaks** in the game's UI apps editor. It shows as a small button with a coloured dot:

- **green**: every enabled tweak is working
- **yellow**: a tweak is inactive, usually because something it needs is missing (e.g. BeamNG.Earth isn't loaded)
- **red**: a tweak hit an error
- **grey**: all tweaks are off

Click it to open one card per tweak, with an on/off switch, its status, the last thing it did and the last error. Your on/off choices are saved.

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

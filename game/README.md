# Terminal Game

A keyboard-only puzzle in a fictional terminal. It runs entirely inside Godot. The files, commands and connections all live in memory, and each launch starts a new session.

## Run

The supplied macOS build is available as a [ZIP archive](build/Terminal%20Game-macOS.zip).

Import `project.godot` in Godot 4.6.2 and press F5. The main scene is `main.tscn`. No add-ons, network connection or external assets are needed.

To run from a fresh checkout with Godot on your path, use the following commands from this project directory.

```sh
godot --headless --import
godot --path .
```

## Test

```sh
godot --headless --script res://tests/playthrough.gd
```

The test loads the actual scene, sends keyboard events and advances the display clocks. It covers command parsing, port transitions, damage, recovery, the fourth drop, duplicate letters, the timed ending and page generation across 64 seeds.

## Export for macOS

With the matching Godot export templates installed, run

```sh
mkdir -p build
godot --headless --export-release macOS "build/Terminal Game.app"
```

The preset builds a universal app with a local ad hoc signature. Public distribution would require separate signing and notarization.

## Project layout

- `src/session.gd` holds the virtual filesystem, generated page, inventory and key rules.
- `src/home.gd` implements the prompt, transcript, command handlers and timed print head.
- `src/centauri.gd` handles navigation, mining, feedback and return to Home.
- `src/phosphor.gd` and `src/banner.gd` define the fixed-width text display and boot art.
- `src/sound.gd` scans two supplied tile silhouettes into wavetables for the sound effects and machine hum. The design assets contained no recorded audio.
- `src/main.gd` routes keyboard events and coordinates the two systems. A single CRT material above both views uses the original shader defaults.

See [NOTICES.txt](NOTICES.txt) for asset credits and the shader license.

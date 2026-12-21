# Terminal Port

A game that is nothing but a terminal. Learn the home system's three commands, port into
**centauri** (a corrupted system read as raw bytes), break bytes out of it one hit at a time,
and use what you carry home to open `whoami`.

Built from the design doc in [the design document](../designs/Design%20Doc.md).

## Run

The supplied macOS build is available as a [ZIP archive](build/Terminal%20Port-macOS.zip).

Godot 4.6, Compatibility renderer. Open `project.godot` and press F5, or:

```bash
godot --path .
```

F11 toggles fullscreen. `-- --seed N` fixes the field and the key for a run.

## How it fits together

| File | What it is |
| --- | --- |
| `term.gd` | `Term`: a fixed-width character grid with a block cursor and timed printing (`Mode.CHAR` / `WORD` / `LINE`), word wrap, reverse video. Glyphs sit centred in their cells; `▮` (in neither font) is drawn as a bar on the font's pixel grid. |
| `home.gd` | The home shell: boot, `list` / `open` / `port` / `peek`, the locked `whoami`, type-ahead, history (↑/↓), the ending. Pixellari at 24 px (3× its pixels), 56 × 22. |
| `centauri.gd` | Centauri: byte-dump boot, the ▮ field (76 × 33, DigitalDisco at 16 px), cursor, hits, breaks, garbled messages, exit. |
| `game_state.gd` | What survives between visits: the field (`FastNoiseLite`, cut by quantile so red 64%, yellow 24%, green 9%, blue 3%), hits, `collec.byt`, unlocks, and whoami's key. |
| `sfx.gd` | Every sound, synthesised at start-up (the design's assets have none). |
| `shaders/crt.gdshader` | The CRT shader by assetsmith, verbatim, default settings, over both systems. |

Rules the design sets, and where they live:

- Blocks take 5 / 10 / 25 / 50 hits (`GameState.HARDNESS`). Each hit removes pixels in a
  dither order, so a block passes through ▓ ▒ ░ (`_draw_block`).
- The 4th block broken drops `peek.key` (`GameState.PEEK_AT`).
- whoami's key is 15 ▮: 8 red, 4 yellow, 2 green, 1 blue, shuffled. A key is valid when every
  character is a byte in `collec.byt` of that ▮'s colour, no byte used twice
  (`GameState.match_key`). Typed characters take the colour of the byte they'd use.

## Tests

```bash
godot --headless --path . -s tests/probe.gd
```

Plays the whole game with simulated keys at 40× speed (every home error message, the port,
mining by cursor and space, `peek`, the key, `Fin.`) and prints `PROBE OK`.

```bash
godot --path . -s tests/render_screens.gd -- /tmp/shots
```

Saves frames of each screen with the CRT on (needs a window).

`tools/make_icon.gd` rebuilds `icon.png` from `assets/sprites/port_key.png`.

## Exports

`Web` (to `build/web`) and `macOS` (universal, ad-hoc signed, to `build/macos`) presets.
No itch target yet.

## Credits

- Fonts and palettes came with the design: Pixellari by Zacchary Dempsey-Plante (home),
  DigitalDisco by jeti (centauri).
- [CRT Screen: Scanlines, Curvature, RGB Mask, Vignette](https://godotshaders.com/shader/crt-screen-scanlines-curvature-rgb-mask-vignette/)
  by assetsmith, MIT (`shaders/crt.LICENSE`).
- Icon: a key from Kenney's pixel input prompts (CC0), via the design's `Tiles (White)`.

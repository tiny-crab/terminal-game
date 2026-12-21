# Terminal Game

A keyboard-only game set inside a fictional operating system. Explore its files and port into a corrupted system through a shared CRT terminal.

## Run

Import `project.godot` in Godot 4.6 and press F5. The game starts at a terminal prompt.

The web build is in [build/web](build/web). Serve that directory over HTTP and open `index.html`.

## Credits

- Home uses Pixellari by ZaccharyDempseyP. Centauri uses DigitalDisco by jeti. Both fonts and palettes came with the design. Centauri's palette also supplies the waveform for the terminal bell.
- The [CRT shader by assetsmith](https://godotshaders.com/shader/crt-screen-scanlines-curvature-rgb-mask-vignette/) uses its original defaults in both systems. See [the MIT license](shaders/crt.LICENSE).

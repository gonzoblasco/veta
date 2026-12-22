# VETA

Open-source 3D real-time strategy prototype about mining the last accessible vein of a stripped planet. Two machine factions, finite ore, energy as a flow, salvage from wrecks, and a map that changes as you dig.

Built with **Godot 4.7.2**, GDScript, primitive meshes and flat-shaded materials. No external art assets.

![VETA main menu](docs/capturas/e7-menu.png)
![VETA gameplay slice](docs/capturas/e4-01.png)

## Status

E8 on top of the E7 vertical slice: a real game shell (intro, main menu, how to
play, settings and pause) over the playable loop from first ore to a destroyed
Forge, with the map under fog, a tactical minimap and fully synthesized audio.
E8 adds a drill panel and a measured bench.

- Drill panel: selecting one of your drills shows the vein reserve, the real net
  extraction rate (the same function the economy uses) and the time to depletion
  as `mm:ss`. Without energy the rate is 0 and the panel says why; an empty vein
  shows `agotada`. It refreshes at 5 Hz, the same cadence as the selection card, and hides in pause and menus.
- Team network: only repeaters, refineries and forges of the drill's own team
  change its rate. An enemy repeater next to your drill does not network it.
- Bench (`scenes/bench.tscn`, windowed): 50, 100 and 200 units for 20 s, with fps
  average and 1% low, plus order latency over 100 orders per size. Run with
  `-- --vsync=off` for a second table without the vsync cap. Results and hardware
  are in `docs/medidas/e8-bench.md`.

- Intro with the VETA wordmark and click-to-start (unlocks audio), then a main
  menu: Start, How to play, Settings, Quit. The world is generated on Start, not
  on scene load, so no menu simulates the map behind itself.
- Pause with `Esc`: the tree is frozen and the HUD hides. Resume, settings,
  restart or main menu. Music ducks, the drill loop and one-shots stop; `Esc`
  resumes, and inside settings `Esc` goes back to the pause list.
- Settings: Master / Music / SFX sliders from 0 to 100 plus mute, applied
  instantly and persisted to `user://settings.cfg`. Mute restores the previous
  master volume.
- Victory and defeat screens state the cause and offer Retry and Main menu.
- RTS camera, box selection, control groups.
- Finite ore veins, drills, relays, refineries, solar and energy.
- Four unit roles: explorer, tank, artillery, constructor.
- Enemy waves, damage, death, victory and defeat.
- Dynamic HUD with true net rates.
- Fog of war: 64x64 cell grid over the 120 m map, three states, 5 Hz update, enemy
  units and structures hidden outside vision.
- 220x220 minimap bottom right: own `SubViewport` render, faction blips, click to
  move the camera focus.
- Runtime-synthesized audio on Master/Music/SFX buses: nine effects, a 16 s
  industrial ambient loop at 75 BPM, `M` mute and `+`/`-` in 10% steps. No
  external samples or audio files.
- 373 headless tests (E9 adds unit separation, a selection card and visible
  construction with build times).

Not in this slice: the campaign, save games, graphics options, key remapping,
localization, positional audio, voices, dynamic music layers, constructor repair,
balance, height-based fog, shared ally vision. The art is primitive by design:
the visual direction is set, the polish is not.

## Run

```bash
git clone https://github.com/gonzoblasco/veta.git
cd veta
godot --path .
```

Requires Godot **4.7.2** or a compatible 4.x build. The boot scene is
`scenes/app.tscn` (intro and menus); `scenes/main.tscn` is the world and is only
instantiated when the player presses Start.

## Controls

| Action | Input |
|---|---|
| Pan | `WASD` / arrows, or screen edge |
| Zoom | Mouse wheel (25–90 m height) |
| Rotate | `Q` / `E` in 90° steps |
| Select | Left click |
| Box select | Left drag |
| Move | Right click |
| Attack-move | `Shift` + right click |
| Focus fire | Right click on an enemy |
| Control groups | `Ctrl+1…9` assign, `1…9` recall |
| Build | Bottom catalogue buttons |
| Cancel build | Right click or `Esc` |
| Focus camera | Left click on the minimap |
| Mute audio | `M` (Master bus) |
| Master volume | `+` / `-` in 10% steps |
| Pause | `Esc` |
| Resume | `Esc` while paused |

## Tests

```bash
timeout 180 godot --headless --path . --scene res://tests/run_tests.tscn
```

Do not add `--quit-after`: it cuts the run a few frames in, before the async
cases, and an incomplete run is not green. The runner exits with code 2 if it
ends before `=== SUMMARY`.

Expected tail: `=== SUMMARY: 373 passed, 0 failed ===`. Under a sandbox that
cannot write `user://`, the two settings cases fail because they cannot write
`settings.cfg`.

## Capture

```bash
# main menu, 1600x900
godot --path . --scene res://scenes/capture_menu.tscn

# gameplay, 1600x900
godot --path . --scene res://scenes/capture.tscn
```

Writes `docs/capturas/e7-menu.png` (the real shell, intro skipped the way a click
does) and `docs/capturas/e4-01.png` (fog and minimap in frame). Headless has no
framebuffer and both scenes refuse on purpose with exit code 2.

## Docs

- [`docs/GDD.md`](docs/GDD.md) — game design document (Spanish).
- [`docs/BRIEF-GRAFICO.md`](docs/BRIEF-GRAFICO.md) — visual brief and references.
- [`docs/E3-SLICE.md`](docs/E3-SLICE.md) — acceptance contract for the slice.
- [`docs/E4-FOG-MINIMAP.md`](docs/E4-FOG-MINIMAP.md) — fog of war and minimap contract.
- [`docs/E6-AUDIO.md`](docs/E6-AUDIO.md) — synthesized audio contract.
- [`docs/E7-MENUS.md`](docs/E7-MENUS.md) — menu, pause and settings contract.
- [`docs/E8-READABLE-DRILL-BASELINE.md`](docs/E8-READABLE-DRILL-BASELINE.md) — drill panel and measured baseline contract.
- [`docs/medidas/e8-bench.md`](docs/medidas/e8-bench.md) — bench report (raw tables, hardware read at runtime).
- [`docs/adr/0001-motor-godot.md`](docs/adr/0001-motor-godot.md) — engine decision.

## License

- Code: MIT (see `LICENSE`).
- Docs and images: CC BY 4.0.

VETA is an original project. Total Annihilation is a design reference, not a source of assets or code.

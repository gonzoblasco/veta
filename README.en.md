# VETA

Open-source 3D real-time strategy prototype about mining the last accessible vein of a stripped planet. Two machine factions, finite ore, energy as a flow, salvage from wrecks, and a map that changes as you dig.

Built with **Godot 4.7.2**, GDScript, primitive meshes and flat-shaded materials. No external art assets.

![VETA gameplay slice](docs/capturas/e3-01.png)

## Status

E3 vertical slice: a playable loop from first ore to a destroyed Forge.

- RTS camera, box selection, control groups.
- Finite ore veins, drills, relays, refineries, solar and energy.
- Four unit roles: explorer, tank, artillery, constructor.
- Enemy waves, damage, death, victory and defeat.
- Dynamic HUD with true net rates.
- 71 headless tests.

Not in this slice: fog of war, minimap, audio, pathfinding, constructor repair, balance. The art is primitive by design: the visual direction is set, the polish is not.

## Run

```bash
git clone https://github.com/gonzoblasco/veta.git
cd veta
godot --path .
```

Requires Godot **4.7.2** or a compatible 4.x build.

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

## Tests

```bash
godot --headless --path . --scene res://tests/run_tests.tscn
```

Expected tail: `=== SUMMARY: 71 passed, 0 failed ===`.

## Capture

```bash
godot --path . --scene res://scenes/capture.tscn
```

Writes `docs/capturas/e3-01.png`. Headless has no framebuffer and refuses on purpose.

## Docs

- [`docs/GDD.md`](docs/GDD.md) — game design document (Spanish).
- [`docs/BRIEF-GRAFICO.md`](docs/BRIEF-GRAFICO.md) — visual brief and references.
- [`docs/E3-SLICE.md`](docs/E3-SLICE.md) — acceptance contract for the slice.
- [`docs/adr/0001-motor-godot.md`](docs/adr/0001-motor-godot.md) — engine decision.

## License

- Code: MIT (see `LICENSE`).
- Docs and images: CC BY 4.0.

VETA is an original project. Total Annihilation is a design reference, not a source of assets or code.

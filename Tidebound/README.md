# Tidebound: The Salt-Glass Archivist - Playable Demo

A single-player vertical slice of the Tidebound concept: pilot a clockwork amphibious skiff across a
drowned archipelago on a repeating tide cycle, ping the water with sonar, salvage what the sea drains
away, and get the first Astrolabe Lens back to Sanctuary Pier before the flood.

Engine: **Godot 4.4** (project opens fine in 4.7). Renderer: **GL Compatibility** (PC and mobile).
Language: GDScript only. **No external assets** - everything (ocean shader, art, UI, sound) is generated in code.

![Title screen](docs/screenshots/01-title-screen.webp)

| | |
|---|---|
| ![Sonar ping](docs/screenshots/03-sonar-ping.webp) | ![Ebb tide](docs/screenshots/04-ebb-tide.webp) |
| ![Echo Eels at the Lens Vault](docs/screenshots/05-echo-eels-lens-vault.webp) | ![Harmonic Cutter lock](docs/screenshots/06-harmonic-cutter-lock.webp) |

![The flood wave](docs/screenshots/07-flood-wave.webp)

This folder is a worked example for learning how a small game is put together. The next section is a
guided tour of the code.

## Reading the code

The game logic and the drawing are kept apart, so you can read one without the other.

1. **`scripts/rules.gd`** - start here. Plain constants: the tide curve, flood timing, slope and depth limits, prices.
2. **`scripts/sim.gd`** - the whole game as pure logic, with no nodes. You call it once per tick with an input
   dictionary and it updates state and emits events. Because it has no scene tree, it can be tested headless.
3. **`scripts/world_gen.gd`** - builds the same sector every time: terrain, the trench, salvage, creatures.
4. **`scripts/terrain.gd`, `terrain_view.gd` and `shaders/ocean.gdshader`** - the height field and the shader that draws the sea over it.
5. **`scripts/world_view.gd`, `hud.gd`, `menus.gd`** - drawing and UI, reading from the sim.
6. **`scripts/main.gd`** - the glue: reads input, steps the sim, hands the result to the views.
7. **`tests/run_tests.gd`** - 294 assertions on the logic. A good way to see how each rule is meant to behave.


## Run it

1. Open `project.godot` in Godot 4.4 or newer (first open imports the project, a few seconds).
2. Press **F5**. The main scene is `scenes/main.tscn`.

## The loop in this demo

Find a Salt-Glass Tablet on a stele -> decode it at the pier -> at slack water crack the Lens Vault in the
trench with the Harmonic Cutter -> carry the Astrolabe Lens home before the flood wave arrives (1 of 7 lenses).
Scrap and ore pay for four upgrade systems; decoded tablets raise your Archivist rank.

### Tide clock (Demo cycle = 5 minutes; Quick = 2.5, Standard = 15 minutes)

| Phase | What it means |
|-------|---------------|
| HIGH  | Deep water, storms and lightning. Sail, ping, plan. |
| EBB   | The sea drains; run aground and the skiff switches to legs. |
| SLACK | Lowest water. The trench and lens vault are dry. Work fast, stay quiet near Echo Eels. |
| FLOOD | Sirens, then a wall of water sweeps in from the east. Dock at the pier / lit relay or seal the pod. |

## Controls

| Action | Keyboard / mouse | Touch |
|--------|------------------|-------|
| Steer | WASD / arrows | Left-side floating joystick |
| Set waypoint | Click | Tap |
| Sonar ping | Space | PING |
| Sonar frequency (LOW / MID / HIGH) | F | FREQ |
| Skiff / Legs / Pod | 1 / 2 / 3 | MODE |
| Dock, interact, hold to dig, Harmonic Cutter | E (hold to dig) | ACT |
| Decoy buoy | B or right-click | BUOY |
| Torch (anemone snare, barnacle husk) | T | TORCH |
| Silent running | Shift (hold) | QUIET (toggle) |
| Blow ballast (pod surfaces) | X | SURF |
| Chart | M (or click minimap) | tap minimap |
| Zoom | Mouse wheel | Pinch |
| Pause | Esc / P | II |
| Hide help | H | - |

**Guided** mode switches vessel form for you; **Expert** (Settings) makes you do it yourself.
Settings also has cycle length, touch controls (auto / on / off), world labels, volume, and an
*experimental* tilt-steering option (off by default).

## Saving

The pier and the autosave (every 45 s) write `user://tidebound_save.json`. A save is fully validated
before it is applied; a corrupt file is ignored with a message instead of crashing. Settings live in
`user://tidebound_settings.cfg`.

## Project layout

```
scripts/rules.gd         constants: tide curve, flood timing, slope/depth limits, costs
scripts/sim.gd           pure game logic (no nodes) - stepped with an input dictionary, emits events
scripts/world_gen.gd     deterministic sector: terrain, stacks, trench, lagoon, salvage, creatures
scripts/terrain*.gd      height field (16-bit RGBA texture) + shader-driven drawing
scripts/world_view.gd    entity drawing (vessel forms, spots, creatures, particles)
scripts/hud.gd           HUD, minimap, tide dial, banners, toasts
scripts/menus.gd         title, settings, how-to, pause, harbor, win
scripts/touch_controls.gd multitouch joystick + buttons + pinch
scripts/sfx.gd           procedural sound
scripts/save_system.gd   save/load
tests/run_tests.gd       294 headless assertions
tests/bot.gd             headless bot that plays the full loop
tests/shots.gd           screenshot harness (needs a display / xvfb; saves to Godot's user:// folder, in a "shots" subfolder)
```

## Tests (all run headless)

```
godot --headless --import                       # once
godot --headless --script res://tests/run_tests.gd
godot --headless --script res://tests/bot.gd -- all      # also: quick | demo | standard | expert | diag
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --script res://tests/shots.gd
```

## What was verified (on Godot 4.4.1, Linux, software GL, no real GPU)

- 294 logic assertions pass: tide math, vessel limits, sonar, salvage, harbor economy, creatures,
  vault lock, flood wave, save/load, and **world connectivity** (the whole sector, including the
  harbor, stays connected for either vessel at every tide stage).
- The scripted bot completes the full loop (tablet -> decode -> lens vault -> deliver) on all three
  cycle lengths in both Guided and Expert mode.
- The project boots with no script errors; title, HUD, minimap, chart, harbor, touch layout, pause,
  how-to, settings and win screens were rendered and inspected as screenshots.

## What was NOT verified - please test these

- **Real hardware.** Never run on a real GPU, a phone, or an exported Android build. Touch controls were
  checked only as a layout screenshot and with mouse emulation; multitouch and pinch are unproven.
- **Sound.** Audio is procedural placeholder sound. It was generated but never listened to, so
  balance, volume and loop seams are unknown.
- **Feel.** Speeds, tide pacing, damage, prices and the lock minigame difficulty have only been
  exercised by a bot that knows where everything is (it never pings or searches). A human may find
  the demo easier, harder or more confusing than the numbers suggest.
- **Tilt steering** is experimental and untested on a device.
- **Performance** on low-end phones is unmeasured.

## Left out of this slice (from the concept doc)

Tether Harpoon, Salvage Drone, manual ballast trimming, rank-gated tide-zone and weather instruments,
message buoys, the remaining six lenses, additional sectors, and DLC.

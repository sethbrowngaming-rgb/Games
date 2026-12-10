# Sub-Zero Signal: "First 3 Days" Demo

A playable Godot 4.7 demo of **Sub-Zero Signal**, a low-poly acoustic survival horror game. You are the last operator at Kestrel Polar Station, an abandoned 1984 weather outpost. To call in an evacuation you have to:

1. Find the four magnetic tapes that hold the evacuation cipher.
2. Rebuild the Relay Alpha dish.
3. Transmit the cipher before the boiler gives out on the fourth night.

Frost-Wraiths hunt by **heat and radio noise**. They are blind to light and deaf to footsteps. Everything that keeps you alive also gives you away.

- Engine: Godot **4.7** with the GL Compatibility renderer. Targets PC and mobile.
- Language: GDScript only.
- Assets: none to install. Every mesh, sound, texture and particle is generated at runtime.
- Length: one run is 3 in-game days, about 15–25 minutes on "Short days" or 25–35 minutes on "Standard".

## Watch it

- [Trailer](media/Sub-Zero-Signal-Trailer.mp4) (1:12, music only)
- [Narrated walkthrough](media/Sub-Zero-Signal-Walkthrough.mp4) (2:47), with [subtitles](media/Sub-Zero-Signal-Walkthrough.srt)

![Kestrel Polar Station](media/screenshots/02_kestrel_station_calm.png)

| | |
|---|---|
| ![A Frost-Wraith at the station window](media/screenshots/07_wraith_at_the_window.png) | ![The Whiteout Weaver](media/screenshots/09_whiteout_weaver.png) |
| ![Locking a signal on the transceiver](media/screenshots/10_radio_lock_calm.png) | ![Triangulating on the field map](media/screenshots/13_field_map_triangulation.png) |

## Running it

1. Open Godot 4.7, choose **Import**, and select `project.godot` in this folder.
2. Press **F5**. The first import takes a few seconds.

On the title screen, pick **Guided** (lit-up radio helpers, watch readouts, hints) or **Expert** (raw needles and carrier patterns only). Also pick Standard or Short day length.

## Controls

| Action | PC | Gamepad | Touch |
|---|---|---|---|
| Move / look | WASD or arrows + mouse | Left / right stick | Floating stick (left 42% of screen) / drag anywhere else |
| Sprint | Shift | L3 | RUN (hold) |
| Crouch (still + crouched = smaller heat signature) | C or Ctrl | B | CROUCH |
| Interact (some actions are hold-to-do) | E (hold) | A | USE (hold) |
| Tune radio | Mouse wheel, `[` `]`, or Z / X (Ctrl + wheel = fine) | LB / RB | Drag the band dial |
| Radio on / off | T | D-pad left | RADIO |
| Ping (boosts direction finding; very loud to wraiths) | R | D-pad down | PING |
| Hand-crank dynamo (recharges battery) | V (hold) | R3 (hold) | CRANK (hold) |
| Kerosene heater | H | Y | HEAT |
| Flashlight (wraiths can't see light) | F | D-pad up | TORCH |
| Flare gun (thermal decoy; a direct hit blinds a wraith for 8 s) | Q or right mouse | X | FLARE |
| Field map / satchel / audio logs | M / Tab or I / L | Back (map) | MAP / BAG |
| Pause | Esc or P | Start | II |

Touch controls switch on automatically the first time you touch the screen. You can also force them on or off in Settings, which additionally has mouse sensitivity, invert Y, volume, frost-effect strength and fine tuning.

## What's in the demo

**Calm → Storm → Blizzard cycle.** Each day has three phases:

- **Calm:** clear skies, safe to explore.
- **Storm:** visibility drops and the first Static Stalkers come out.
- **Blizzard (night):** close to zero visibility and lethal cold, with the wraiths converging on the station.

A siren warns you 25 seconds before each night. You can sleep through the night in the bunk while the station's defences run unattended.

**Analog radio and triangulation.** The 2–12 MHz band carries several stations:

- The home beacon.
- The Ice Core Shed emergency transmitter.
- Mast 9.
- Supply pods that drop each day.

Lock onto a carrier, then take bearings from two different places. Each bearing is drawn on your field map as a pencil line, and where the lines cross is your target.

**The thermal-spectral tradeoff.** Your heat signature goes up with:

- your body heat,
- the kerosene heater,
- the radio being on,
- sprinting,
- cranking the dynamo,
- pinging,
- firing flares.

Heat and radio keep you alive and draw wraiths at the same time.

**Station power.** The generator runs OFF, LOW or HIGH and burns diesel. Its output is split with a slider between:

- **heaters**, which keep the interior and your core temperature up, and
- **Static Wards**, which keep the window frost from building into a breach.

**The cipher.** Four tapes, one digit each:

| Tape | Location |
|---|---|
| 1 | Ice Core Shed breaker (needs a fuse made at the workbench) |
| 2 | Mast 9 hut floor hatch |
| 3 | Supply pod K-7 |
| 4 | Relay Alpha control box |

Decoding each tape at the mainframe console takes generator power. Relay Alpha has to be rewired in the field. Transmitting takes 20 seconds and pulls every wraith on the plateau to the station.

**Enemies:**

- **Static Stalker:** wanders the plateau, tracks your heat and lunges at you. A lunge costs core temperature and battery.
- **Mimic Broadcast:** a fake carrier. Its modulation skips once every 1.3 seconds, and if you walk up to its source it springs.
- **Whiteout Weaver:** circles you during blizzards. If you look straight at it, it drains your battery, so you track it by sound.
- **Dead Air:** hallucinations that set in when you're cold. The craftable frequency filter blocks them.

**Workbench recipes:** replacement fuse, cable bridge kit (opens a shortcut across the crevasse), flares, insulated parka, extended antenna, frequency filter, sheet-metal windows, generator tune-up, perimeter trip-flares.

**Diegetic zero-HUD.** All information comes from objects in the world:

- **Wristwatch:** phase-time bezel, digital day and clock, core-temperature sub-dial.
- **Transceiver:** VFD frequency readout, SIGNAL / STATIC / BATT needle meters, oscilloscope, band dial, LOCK / BATT / PING / MOD / WRAITH lamps.
- **Wall map:** a paper map on the station wall.
- **Frost overlay:** creeps in from the screen edges as you get colder.

**Also included:** 4 audio logs from the station crew, a save at every dawn (Continue from the title screen), and win and loss screens with run stats. You lose if your core temperature collapses (cold, wraith lunges and window breaches all drain it) or if you haven't transmitted by the time the boiler fails at the end of day 3.

## Project layout

```
scripts/sim.gd            all game logic (pure, testable, no nodes): survival, radio, AI, power, cipher, saves
scripts/rules.gd          every tuning number, recipes, audio-log text
scripts/world.gd          map layout: buildings, crevasse, landmarks, signal sources
scripts/world_view.gd     builds and animates the 3D scene from the sim (terrain, buildings, lights, weather, wraiths)
scripts/hud.gd            wristwatch, transceiver, messages, frost overlay
scripts/panels.gd         workbench, console, generator, map, satchel, logs
scripts/menus.gd          title, pause, settings, how-to-play, end screen
scripts/touch_controls.gd mobile stick, look, dial drag and buttons
scripts/audio.gd          procedural wind, static, carrier beeps, whispers, footsteps
scripts/main.gd           input map, state machine, save/load flow
shaders/                  frost overlay and wraith shimmer
tests/run_tests.gd        200 headless unit checks on the sim
tests/bot.gd              scripted bot that plays complete runs
```

The sim only takes an input dictionary and emits events. The 3D view, HUD and audio read from it and never write to it. That's why the whole game can be tested headless.

## How it was verified

Commands (run from this folder; `godot` = your Godot 4.7 binary):

```
godot --headless --path . --script res://tests/run_tests.gd     # 200 passed, 0 failed
godot --headless --path . --script res://tests/bot.gd -- all     # 8/8 runs won
godot --headless --path . -- --smoke 6000                        # random-input stress run
godot --path . -- --shots <folder>                               # renders 15 reference screenshots
```

- **Unit tests:** 200 checks covering survival math, radio locking and triangulation, mimics, the generator split, window frost and breaches, crafting, cipher decoding and transmitting, all three endings, and save validation (including rejecting a corrupt save).
- **Bot:** a scripted player completes the whole loop: loot, triangulate, craft, decode all four tapes, repair the dish, transmit. It won 8 of 8 runs across Guided/Expert, Standard/Short and different seeds.
- **Smoke test:** random input, with menus and panels opened at random, ran through 3 days and a boiler-failure ending, then restarted, with no script errors.
- **Screenshots:** rendered at 1280×720 and checked by eye. They cover the title screen, station interior, calm and storm exteriors, night wraith, relay dish, landmarks, every panel, the touch layout and the end screen.

## Trailer, walkthrough and screenshots

The `media/` folder holds the finished marketing material: `Sub-Zero-Signal-Trailer.mp4` (1:12, music and no narration), `Sub-Zero-Signal-Walkthrough.mp4` (2:47, narrated, with a matching `.srt` subtitle file) and 15 screenshots at 1920×1080 in `media/screenshots/`. The folder contains a `.gdignore` file, so Godot doesn't import any of it into the game.

- **Narration:** the open-source Kokoro TTS voice.
- **Music:** an original piece synthesized for this trailer, free to use.
- **Resolution:** the videos were recorded at 1280×720 and upscaled to 1080p.

## Film mode (re-recording the media)

`scripts/film.gd` is a scripted camera director that drives the real game. Use it to re-record the marketing material after you change the game. It uses a fixed seed and sets Guided mode, a standard day length, full volume and full frost effects, so every take matches. Your saved settings are not touched.

```
# walkthrough: each scene is held for its narration length (cues file maps scene -> seconds)
godot --path . --write-movie walk.avi --fixed-fps 30 -- --film walkthrough cues.json log.json
# trailer: 68.8 s, every cut lands on a 75 bpm beat (0.8 s)
godot --path . --write-movie trailer.avi --fixed-fps 30 -- --film trailer empty.json log.json
# stills: 15 PNGs (scenes 01-09 without the HUD, 10-15 with it) saved to <folder>
godot --path . --resolution 1920x1080 -- --film stills <folder> log.json
```

- **Recording:** `--write-movie` is Godot's Movie Maker. It records at the project's viewport size (1280×720) no matter what window size you set; upscale it in your editor.
- **Dry run:** add `--headless` and drop `--write-movie`. The script finishes in seconds and prints every scene's start frame and game event, which is handy for checking timing.
- **Log file:** gives the start and end frame of every scene, so narration or music can be lined up afterwards.
- **Changing a shot:** each scene is a short block in `_walkthrough()`, `_trailer()` or `_stills()` that uses the helpers `place`, `walk_to`, `face`, `cam`, `tune_to` and `click`.

## Not yet tested

- **Real phones and tablets.** The touch layout was only checked in rendered screenshots. Real thumb reach, multitouch feel and performance on mobile GPUs still need a device test. Mobile and web exports automatically use a lighter mode with fewer snow particles.
- **Audio on real speakers.** All sound is synthesized and the mix levels were set by reasoning, not by listening. Expect to rebalance wind, static and whisper volumes.
- **Gamepad.** The bindings are registered but were not tried with a physical controller.
- **Difficulty for human players.** The bot plays very well, so a human will probably find nights harder. Tuning lives in `scripts/rules.gd`.
- **Export presets.** None are included. Add Windows, Android or iOS presets in Godot before exporting.

## Reference repos

These repos from the provided list were cloned and read for patterns (save/load and validation, serialization, mobile multitouch, lighting, Godot workflow). The game code itself was written fresh for this demo.

- nikbearbrown/walker-loading-runtime-save-load
- nikbearbrown/walker-loading-serialization
- nikbearbrown/walker-mobile-multitouch-view
- nikbearbrown/walker-mobile-multitouch-cubes
- nikbearbrown/walker-mobile-sensors
- nikbearbrown/walker-3d-global-illumination
- nikbearbrown/figma-to-godot
- nikbearbrown/skills
- nikbearbrown/games-humanitarians-ai

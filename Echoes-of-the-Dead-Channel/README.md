# Echoes of the Dead Channel (demo)

A playable Godot 4.7 demo of **Echoes of the Dead Channel**, a low-poly survival horror game set in KDCH, a flooded broadcast station. The things hunting you are only visible while your radio is tuned to their frequency, and holding that frequency is how they find you.

- Engine: Godot **4.7**, GL Compatibility renderer. Built for PC and mobile.
- Language: GDScript.
- Assets: nothing to install. Meshes, textures and sound effects are generated in code; the only audio files are the 8 voice logs.
- Length: 3 sectors, about 15–20 minutes.

## Watch it

- [Trailer](media/Echoes-of-the-Dead-Channel-Trailer.mp4) (1:28, music only)
- [Narrated walkthrough](media/Echoes-of-the-Dead-Channel-Walkthrough.mp4) (3:44), with [subtitles](media/Echoes-of-the-Dead-Channel-Walkthrough.srt)

![A Static, visible on its frequency](media/screenshots/03_the_static.png)

| | |
|---|---|
| ![The rig locking onto a Static](media/screenshots/09_locking_on.png) | ![It heard you](media/screenshots/10_it_hears_you.png) |
| ![The Repeater at its payphone](media/screenshots/05_the_repeater.png) | ![The Dead Air filling a corridor](media/screenshots/06_dead_air.png) |
| ![Statics on the roof](media/screenshots/07_rooftop_statics.png) | ![Touch controls](media/screenshots/16_touch_controls.png) |

All 16 screenshots are in [`media/screenshots/`](media/screenshots/).

## Running it

1. Open Godot 4.7, choose **Import**, and select `project.godot` in this folder.
2. Press **F5**.

## Controls

| Action | PC | Gamepad | Touch |
|---|---|---|---|
| Move / look | WASD + mouse | Left / right stick | Left thumb / right thumb |
| Tune the rig | Mouse wheel, or Z / C | LB / RB | Spin the dial |
| High gain (sees farther, drains battery, makes noise) | Right mouse (hold) | LT | GAIN |
| De-tune (break a lock-on) | Space | B | DE-TUNE |
| Use / pick up (some actions are hold-to-do) | E | A | USE |
| Magnetic tape decoy | G | X | DECOY |
| EMP flare | Q | Y | EMP |
| Flashlight | F | Back | LIGHT |
| Run / crouch | Shift / Ctrl | L3 / R3 | RUN / CROUCH |
| Fuse switches | 1–4 | D-pad | On-screen switches |
| Pause | Esc | Start | II |

Touch controls switch on the first time you touch the screen.

## How it plays

**The dial is 88.0–108.0 MHz.**

- **97–108 is salvage:** copper, broadcast tapes, keycards, and the frequencies for doors and transmitters. June's reel logs sit in the middle of the band.
- **88–97 is threats.** Tune near a Static and you can see it. Hold its exact frequency and it locks on, then lunges. De-tune and it loses you.

**One run:**

1. Prep in the **Safe Booth**: craft decoys and flares from copper, spend vacuum tubes on rig upgrades.
2. **Scavenge and tune** through a sector.
3. **Evade** with de-tuning, decoys, breakers and EMP flares.
4. **Extract** at the elevator before the battery dies or the Dead Air fills the sector. Dying loses what you were carrying.

**The three sectors:**

| Sector | What's in it |
|---|---|
| 1. The Intake Hall | One Static. Find the keycard, open the magnetic lock, restore the first sub-station transmitter. |
| 2. The Tape Vault | Flooded corridors, water that goes live next to a broken junction box, a fuse reroute with its order hidden on one frequency, and the Repeater at its payphone. |
| 3. The Rooftop Spire | Two Statics on different frequencies in a thunderstorm. Lock three carrier signals in order to send the evacuation beacon. |

**Rig upgrades:** sweep speed, battery efficiency, decoy capacity, waterproof boots.

**Cross-progression:** the TRANSFER tab in the Safe Booth turns your save into a code. Paste it into the game on another device to carry your progress over.

## Demo vs. the full concept

- The full game has 5 sub-station transmitters and 12 reel logs. The demo has 2 transmitters plus the rooftop beacon, and 8 logs.
- The concept doc says high frequencies are loot and low ones are threats, but its sample session has loot at 92.4 and a threat at 104.1. This demo follows the first version: **high = loot, low = threats**. The split is `THREAT_BAND_TOP` in `scripts/rules.gd`, and each object's frequency is in `scripts/levels.gd`.
- Monetization and DLC are not in the demo.

## Project layout

```
scripts/sim.gd            all game logic, no nodes: movement, tuning, AI, water, Dead Air, objectives
scripts/rules.gd          every tuning number, recipes, upgrade costs, reel-log text
scripts/levels.gd         the three sector maps as text grids, plus where everything goes
scripts/world_view.gd     builds and animates the 3D scene from the sim
scripts/rig.gd            the CRT-Tuner in your hand
scripts/rig_screen.gd     what the rig's screen draws (frequency, scope, battery, health)
scripts/booth_view.gd     the Safe Booth room
scripts/profile.gd        save file, crafting, upgrades, transfer codes
scripts/audio.gd          procedural hum, static, whispers, screeches; plays the reel logs
scripts/menus.gd          title, how to play, Safe Booth, pause, results
scripts/hud.gd            prompts, messages, subtitles
scripts/touch_controls.gd thumbstick, rotary dial and buttons
scripts/main.gd           input map and state machine
shaders/                  PS1 vertex snapping, CRT screen, reveal glow, water, fog
tests/                    headless tests, a bot that plays the game, a UI test
```

To learn from the code, start with `levels.gd` (you can edit a map by typing in it), then `sim.gd`. The sim takes an input dictionary and emits events; the view, rig and audio only read from it. That is why the game can be tested without opening a window.

## How it was checked

From this folder, with `godot` as your Godot 4.7 binary:

```
godot --headless --path . --script res://tests/run_tests.gd      # 227 checks, includes the bot
godot --path . --fixed-fps 30 res://tests/ui_smoke.tscn          # clicks through the real game
```

- **Logic tests:** 227 checks, all passing. They cover the maps, tuning, lock-on, decoys, live water, the Dead Air, crafting, saves and transfer codes.
- **Bot:** a scripted player finishes all three sectors, on three seeds each.
- **UI test:** drives the menus, keyboard, pause, touch stick, touch dial, extraction, death and abandoning a run.

## Re-recording the media

`scripts/film.gd` drives the real game to make the screenshots and videos. It uses its own save file, so your progress is untouched.

```
godot --path . --resolution 1920x1080 --fixed-fps 30 -- --film stills /absolute/output/folder
godot --path . --write-movie walk.avi --fixed-fps 30 -- --film walkthrough /absolute/path/to/media/walkthrough-cues.json
godot --path . --write-movie trailer.avi --fixed-fps 30 -- --film trailer
```

The videos were recorded at 1280×720 and upscaled to 1080p. Narration and the reel logs use the open-source Kokoro TTS. The trailer music is an original piece synthesized for this demo.

## Not tested yet

- **A real phone.** The touch controls were tested with simulated touches. Thumb reach, haptics and mobile performance need a device.
- **A physical gamepad.** The buttons are mapped but no controller was plugged in.
- **Sound on real speakers.** Volumes were set without listening on hardware and will probably want rebalancing.
- **Difficulty for people.** The bot proves each sector can be finished, not that it feels fair.
- **Export presets.** None are included. Add Windows, Android or iOS presets in Godot before exporting.

## Reference repos

Read for patterns while building this; the game code is written fresh.

- nikbearbrown/walker-mobile-multitouch-view
- nikbearbrown/walker-loading-runtime-save-load
- nikbearbrown/walker-3d-global-illumination
- nikbearbrown/walker-mobile-sensors
- nikbearbrown/skills
- nikbearbrown/brutalist.art (the idea of QC'ing sampled frames from the finished videos)

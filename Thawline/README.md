# Thawline: Free Demo (Sector 1 / Relay 1)

A playable Godot 4.7 demo of **Thawline**, a low-poly survival horror game for PC and mobile. You are a lone expedition driver in an endless polar whiteout. Your Snowcat only burns one fuel: ancient ice cores. Every core you thaw gives you heat and BTU, and also raises **Resonance**, which wakes the trapped echoes of a vanished expedition.

Play it free: **https://o2cool168.itch.io/thawline**

- Engine: Godot **4.7** with the GL Compatibility renderer. Targets PC and mobile.
- Language: GDScript only.
- Assets: none to install. Every mesh, sound, shader and particle is generated at runtime.
- Length: one run is about 3 to 6 minutes.

## Watch it

- [Trailer](media/Thawline-Trailer.mp4) (0:57, music only)
- [Narrated walkthrough](media/Thawline-Walkthrough.mp4) (3:21), with [subtitles](media/Thawline-Walkthrough.srt)

![The Snowcat at dusk](media/screenshots/02-snowcat.png)

| | |
|---|---|
| ![Probing the snow for cores](media/screenshots/04-probe-pulse.png) | ![Drilling an ice core](media/screenshots/05-drill.png) |
| ![Thawing a core in the furnace](media/screenshots/07-thaw.png) | ![The Static, a blind stalker](media/screenshots/08-static.png) |
| ![A signal flare](media/screenshots/09-flare.png) | ![The relay comes online](media/screenshots/15-relay-online.png) |

## Running it

1. Open Godot 4.7, choose **Import**, and select `project.godot` in this folder.
2. Press **F5**.

Or play the free demo on itch.io (https://o2cool168.itch.io/thawline), or unzip [`build/Thawline-demo-windows.zip`](build/Thawline-demo-windows.zip) and run `Thawline.exe`.

## Controls

| Action | Key |
|---|---|
| Move | W A S D or arrow keys |
| Run (uses stamina, louder) | Shift |
| Probe thump (reveals cores, very loud) | Space or T |
| Drill a core / feed the furnace / use the terminal | Hold E |
| Fire a signal flare (blinds echoes, checks false lights) | F |
| Craft a flare (30 BTU, near the Snowcat) | C |
| Dampening shroud on / off (near the Snowcat) | G |
| Turn the camera | Q / R, or right mouse drag |
| Start / pause / help | Enter / Esc / H |

## What's in the demo

- **The Thaw-Haunt loop:** probe, drill, carry, thaw. Burning ice gives BTU and heat but raises Resonance.
- **Acoustic survival:** walking, running, drilling, thumping and the furnace all make noise. A needle dial shows how loud you are.
- **Three echoes:** the **Static** (a blind stalker that follows sound), the **Frost-Walker** (appears at critical Resonance), and the **Mimic Flare** (a decoy beacon).
- **Tools:** thermal hand-drill, acoustic probe, signal flare gun, dampening shroud.
- **Two currencies:** BTU (burn and craft) and Archive Data (from black boxes; spend it at the radio relay).
- **Storms** that drain body heat and cut visibility.
- **The goal of the demo:** collect two Archive Data, take them to the relay, and power it. The full game has five relays and the Central Borehole.

Five ice fields (seeds) rotate each time you start a new expedition.

## How it is built

| File | What it does |
|---|---|
| `scripts/sim.gd` | The whole game rules as plain logic, with no scene nodes. This is what the tests run headless. |
| `scripts/world.gd` | Terrain, crevasses, cores and the relay, generated from a seed. |
| `scripts/world_view.gd` | Builds and animates the 3D scene from the sim state. |
| `scripts/hud.gd`, `shaders/frost.gdshader` | The HUD and the frost overlay. |
| `scripts/audio.gd` | All sound is synthesized at startup (wind, furnace, drill, echoes, footsteps). |
| `scripts/puffs.gd` | A small billboard puff emitter (smoke and sparks). |
| `scripts/rules.gd` | Every tuning number and line of text. |
| `tests/` | 50 headless checks plus a bot that plays five seeds. |
| `scripts/film*.gd`, `tools/`, `film/` | The tooling that recorded the trailer, walkthrough and screenshots from the real game. |

Run the tests with:

```
godot --headless --path . --script res://tests/run_tests.gd
```

## Making the videos

The footage is recorded inside the game by `scripts/film.gd` (Godot Movie Maker). The narration uses the Windows speech voice, the trailer score is synthesized by `tools/make_trailer_music.py`, and `tools/assemble_videos.ps1` mixes them with ffmpeg. See the `tools/` folder.

## Store page copy

The itch.io description and video descriptions are in [`descriptions/`](descriptions/).

# Echo Bell: Deep Ocean Salvage (demo)

A playable Godot 4.7 demo of **Echo Bell**, a low-poly salvage and stealth sim. You pilot a brass diving bell down a shifting canyon. The only way to see is your own sonar, and every ping is also a shout.

- Engine: Godot **4.7**, GL Compatibility renderer. Designed for PC and mobile; the build in this repo is tested on Windows only.
- Language: GDScript.
- Assets: nothing to install. Meshes, textures and every sound effect are generated in code.
- Length: 3 contracts, about 15 minutes. Free on itch.io: <https://o2cool168.itch.io/echo-bell-deep-ocean-salvage>

## Watch it

- [Trailer](media/Echo-Bell-Trailer.mp4) (1:00, music only)
- [Narrated walkthrough](media/Echo-Bell-Walkthrough.mp4) (3:04), with [subtitles](media/Echo-Bell-Walkthrough.srt)

![Pinging a Twilight wreck](media/screenshots/05_twilight_wreck.png)

| | |
|---|---|
| ![A wide ping maps the canyon](media/screenshots/04_descent_ping.png) | ![A narrow ping lights one thing](media/screenshots/07_narrow_cone.png) |
| ![An Echo-Eater passes the glass](media/screenshots/09_echo_eater.png) | ![A Siren Jelly's shock trips the breakers](media/screenshots/10_siren_emp.png) |
| ![A Trench Stalker locked onto your heat](media/screenshots/11_trench_stalker.png) | ![The USS Caldera wreck](media/screenshots/12_caldera_wreck.png) |

All 17 screenshots are in [`media/screenshots/`](media/screenshots/).

## Running it

1. Open Godot 4.7, choose **Import**, and select `project.godot` in this folder.
2. Press **F5**.

Or skip Godot: [`build/Echo-Bell-Windows.zip`](build/Echo-Bell-Windows.zip) holds a Windows build (one `.exe`, the data is inside it).

## Controls

| Key | Action |
|---|---|
| W / S | Thrust forward / back |
| A / D | Turn the bell |
| Mouse | Look around the glass (aim) |
| Click / Space | Sonar ping |
| R / Tab | Wide / narrow ping |
| Q / E | Flood to sink / pump to rise |
| C | Claw: cut chain, pry hatch, grab |
| X | Launch decoy buoy |
| F | Patch a leak (or click it) |
| B | Emergency blow ballast |
| V | Drop the least valuable cargo |
| 1 2 3 4 | Breakers: propulsion, lights, sonar, scrubber |
| 0 | Silent running (everything off but the scrubber) |
| Esc | Pause |
| H | Help |

Touch controls (on-screen stick, ping button, cockpit buttons) switch on when the game sees a touchscreen.

## How it plays

**Pings are light and noise.** A wide ping maps the whole canyon and wakes everything that listens. A narrow ping shows only what you aim at and is nearly silent.

**Three things live down there:**

| Creature | Hunts by | How to survive |
|---|---|---|
| Echo-Eater | Sound | Wide pings, thrusters and scrapes call it. Go silent and drift. |
| Siren Jelly | Looks like cargo | Its glow mimics salvage. Its shock trips every breaker for 10 seconds. |
| Trench Stalker | Heat and light | Cut the floodlights, sonar and thrusters (scrubber only) and it loses you. |

**One run:**

1. Pick a contract on the **salvage barge**, buy decoys and foam, spend credits on upgrades, and keep paying the lease.
2. **Dive.** Ping, creep, and use the claw to cut chains, pry hatches and grab cargo.
3. Watch the **weight and buoyancy**: every item on the rack makes the bell heavier.
4. **Surface** before the oxygen or battery runs out. Dying costs a rescue fee.

**The three contracts:**

| Contract | Zone | What's in it |
|---|---|---|
| Shallow Scrap Run | Sunlight | A chained safe and scrap on the shelf, with a sleeping Echo-Eater. |
| Twilight Black Boxes | Twilight | Two flight recorders sealed in a freighter's hatches, in a current, with Siren Jellies drifting through the approach. |
| USS Caldera: Log I | Twilight | A Trench Stalker patrols the research ship's wreck, and there are hot vents. Each time you finish it you bring up the next of five logs. |

**Upgrades in the demo:** hull reinforcement I, battery bank, magnetic thrusters, hydraulic claw II, reserve air tank, repair drone.

## Demo vs. the full concept

- The full game opens the **Midnight and Trench zones** ($3.99). In this demo, Hull Reinforcement II and the automated sonar buoy are shown on the barge as "Full game" and can't be bought.
- Monetization, accounts and online features are not in the demo.
- The five USS Caldera logs are all readable in the demo, but only by replaying the Caldera contract.

## Project layout

```
scripts/rules.gd         every tuning number: items, contracts, upgrades, log text, tips
scripts/world.gd         generates the canyon, wrecks and cargo for each contract
scripts/sim.gd           all game logic, no nodes: physics, sonar, noise, AI, claw, leaks, settlement
scripts/world_view.gd    builds and animates the 3D scene from the sim
scripts/cockpit.gd       the HUD overlay: gauges, breakers, glass cracks, touch buttons
scripts/ui.gd            title, barge, briefing, debrief and help screens
scripts/audio.gd         synthesized engine hum, pings, creature calls, alarms
scripts/profile.gd       save file and upgrades
scripts/main.gd          input map and state machine
shaders/sonar.gdshader   the ping reveal
tests/                   headless tests and a bot that plays the game
film/ scripts/film*.gd   the director that records the screenshots and videos
tools/                   narration, timelines, music and video assembly scripts
export_presets.cfg       Windows preset
build/                   the exported Windows build, zipped
descriptions/            itch.io page text and the trailer and walkthrough video descriptions
media/                   trailer, walkthrough, subtitles and screenshots
```

To learn from the code, start with `rules.gd` (change a number and re-run), then `sim.gd`. The sim takes an input dictionary each step and emits events; the view, cockpit and audio only read from it. That is why the game can be tested without opening a window.

## How it was checked

From this folder, with `godot` as your Godot 4.7 binary:

```
godot --headless --path . --script res://tests/run_tests.gd
```

- **Logic tests:** 68 checks, all passing. They cover the canyon, buoyancy, noise, all three creatures, claw and cargo, leaks and foam, and settlement.
- **Bot:** a scripted pilot dives each contract. With no creatures it finishes all three. With creatures it finished **4 of 4** shallow runs, **1 of 4** black-box runs and **0 of 4** Caldera runs, loud or stealthy. The bot can't think or go silent on purpose, so read those numbers as a floor, not as proof that the Caldera contract is fair. A human player has not tried it.
- **Windows export:** the exported `.exe` launches and exits cleanly. Nobody has played a full session from it.

## Re-recording the media

`scripts/film.gd` drives the real game to make the screenshots and videos. It uses its own save file.

The PowerShell scripts in `tools/` copy `tools/film_override.cfg` to `override.cfg` to force an exact 1920×1080 movie, then delete it. Never ship `override.cfg`; the export preset excludes it.

```
godot --fullscreen --path . -- --film stills /absolute/output/folder
powershell tools/make_narration.ps1          # Windows voice to media/narration
python tools/make_timeline.py                # narration lengths to film/walkthrough_timeline.json
powershell tools/render_walkthrough.ps1      # one AVI per segment
python tools/assemble_walkthrough.py .       # needs ffmpeg
python tools/make_trailer_music.py           # needs numpy and scipy
powershell tools/render_trailer.ps1
python tools/assemble_trailer.py .
```

Videos are 1920×1080 at 30 fps. The narration uses the Windows built-in "Microsoft David" voice. The trailer music is an original piece synthesized for this demo.

## Not tested yet

- **A real phone.** The touch layout exists in code but no Android or iOS export has been made, so thumb reach and performance are unknown.
- **A physical gamepad.** There are no gamepad mappings.
- **Sound on real speakers.** The sounds were mixed by numbers and spectrograms, not by listening, so levels will probably want rebalancing.
- **Difficulty for people.** The bot's results above are the only data. The Caldera contract especially needs a human playtest.
- **Other platforms.** Only a Windows export preset is included. Add Android or Web presets in Godot before exporting.

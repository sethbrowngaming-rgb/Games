# Tidebreak Courier: Free Demo (Sector 1, Gull's Crest Lagoon)

A playable Godot 4.7 demo of **Tidebreak Courier**, a low-poly ocean survival sim. You pilot a rickety mail skiff between three islands. The wind is your engine and your biggest threat: over-trim the sail in a gust and the boat heels, the cargo shifts, and you can capsize.

- Engine: Godot **4.7** with the GL Compatibility renderer. Keyboard on PC, touch controls built in for mobile.
- Language: GDScript only.
- Assets: none to install. Every mesh, texture, sound and the music are generated at runtime.
- Length: one delivery run is about 2 minutes; the full demo loop (contracts, rig, voyage, delivery, upgrades, second leg) is 10 to 20 minutes.

## Watch it

- [Trailer](media/Tidebreak-Courier-Trailer.mp4) (about 1:07, music only)
- [Narrated walkthrough](media/Tidebreak-Courier-Walkthrough.mp4) (about 4:28, a smaller 1080p copy to fit GitHub's file limit), with [subtitles](media/Tidebreak-Courier-Walkthrough.srt)

![Harbor at dawn](media/screenshots/05_harbor_dawn.png)

| | |
|---|---|
| ![Heeling in a gale](media/screenshots/09_gale_heel.png) | ![Salvaging a wreck with a Tide-Jaw crab nearby](media/screenshots/12_salvage_and_crab.png) |
| ![Flare in the fog bank](media/screenshots/13_fog_and_flare.png) | ![Beacon at dusk](media/screenshots/16_beacon_at_dusk.png) |

## Running it

**Play the Windows build:** unzip `release/Tidebreak-Courier-Windows.zip` and run `TidebreakCourier.exe`. If Windows SmartScreen warns about an unknown publisher, choose *More info*, then *Run anyway*.

**Run from source:**

1. Open Godot 4.7, choose **Import**, and select `project.godot` in this folder.
2. Press **F5**. The first import takes a few seconds.

On the title screen, **Auto-Trim Assist** is on by default. Turn it off for the full sailing model.

## Controls

| Action | PC | Touch |
|---|---|---|
| Rudder | A / D | Drag left or right on the left half of the screen |
| Sail trim (boom) | Q / E | Drag left or right on the right half of the screen |
| Bilge pump (hold) | P | PUMP |
| Patch a leak (hold) | X | PATCH |
| Fire a flare | F | FLARE |
| Winch a wreck (hold) | G | WINCH |
| Ballast | Z / C or the slider (in port) | Ballast slider |
| Pause | Esc | |

## What's in the demo

**The loop.** Contract selection, then Rig and Prep, then the Voyage, then Hazards and Salvage, then Delivery and Payout, then back to port with new contracts and upgrades.

- **Sailing.** Trim and rudder are independent. A polar table gives speed by angle to the wind, with a no-go zone under 38 degrees off the bow. A gust boosts your speed if you ease the sail to meet it, and heels the boat if you over-trim. Cargo shifts above 40 degrees of heel; the skiff capsizes above 62 degrees for 1.1 seconds.
- **Cargo.** Six cargo types with different mass and fragility. Crates sit in deck slots; where you stow them moves the center of gravity. Ballast trades speed for steadiness.
- **Seasons.** Calm Trades, Squall Season and Gale Surge change wind, gusts, squalls, fog and swell. The barometer falls before a Siren Squall.
- **Hazards.** Squalls, wrecks guarded by Tide-Jaw crabs, drifting ghost-logs, barnacle leeches, whirlpools and fog banks.
- **Equipment.** Bilge pump, patch kit, magnetic winch, flare gun.
- **Docking.** Under 1.4 m/s for 0.9 s inside the docking ring. A soft docking pays 10% more.
- **Economy.** Shell-Brass from deliveries and Salvage Scrap from wrecks buy eight upgrades.
- **Beacon network.** The demo lights the Highspire beacon (1 of 5).

## How it is built

| File | Job |
|---|---|
| `scripts/rules.gd` | Every tuning number, table and text line |
| `scripts/world.gd` | Generates the archipelago, wrecks and offers per seed |
| `scripts/sim.gd` | Pure logic, stepped at 30 Hz with an input dictionary: sailing, heel, cargo, weather, hazards, docking, payouts |
| `scripts/bot.gd` | Autopilot used by the tests, the Auto-Trim demo and the film director |
| `scripts/world_view.gd`, `boat_view.gd`, `meshkit.gd`, `puffs.gd` | Builds and animates the 3D scene from the sim (flat-shaded meshes, water shader, spray and wake) |
| `scripts/hud.gd`, `port_ui.gd` | Diegetic voyage HUD and the port screens |
| `scripts/audio.gd` | Synthesized wind, waves, creaks, gulls, bells and the score |
| `scripts/main.gd` | Input map and the state machine |
| `scripts/film*.gd` | Director that records stills, walkthrough and trailer from the real game |

The sim never touches nodes. The view, HUD and audio only read its state and events, so the whole game can be tested headless.

## Checks

- `godot --headless --path . --script res://tests/run_tests.gd`: 131 passed, 0 failed.
- The bot completes full deliveries on 5 of 5 seeds on the first leg.

## Media pipeline (`tools/`)

The trailer, walkthrough and stills are recorded from the real game, not mocked up.

| Step | Tool |
|---|---|
| Narration lines, one per beat | `walkthrough_script.json`, `make_narration.ps1` (Windows SAPI voice) |
| Beat lengths from narration length | `make_timeline.py` |
| Trailer score (synthesized, no samples) | `make_trailer_music.py` |
| Record 1920x1080 with Godot Movie Maker | `render.ps1 -Cut stills`, `-Cut trailer`, `-Cut walk` (uses `film_override.cfg` temporarily) |
| Mix audio, encode MP4s, write subtitles | `assemble_videos.py trailer`, `assemble_videos.py walk` |
| Store-page and video text | `make_copy.py` |

Film mode: `godot --path . --fixed-fps 30 --write-movie out.avi -- --film --cut=trailer`.

## Not verified

- Real-phone ergonomics and performance of the touch controls. Only a Windows build was exported and launch-tested.
- The synthesized audio mix was balanced by loudness measurement, not by ear on hardware.
- Human difficulty: the bot sails well, so a first-time player will find the wind harder. Tune it in `rules.gd`.
- The full-game content (the other four lighthouse islands and the multi-sail upgrade) is not built; the demo stops after Highspire.

"""Writes the store-page and video copy to build/copy/.

Run after the walkthrough is recorded: the walkthrough chapter list uses the real beat start times from
build/raw/beats_walk.json. Replace LINK (or edit the files) once the itch.io page is live.
"""
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "build", "copy")
os.makedirs(OUT, exist_ok=True)
LINK = "https://o2cool168.itch.io/tidebreak-courier"

ITCH = """# Tidebreak Courier

**Trim the sail. Read the wind. Deliver the mail.**

The Outer Reef has run out of mail. You have a rickety skiff, a brass barometer and a hold full of crates that would love to slide overboard. *Tidebreak Courier* is a low-poly ocean survival sim where the wind is your engine and your biggest threat.

**Free demo: Sector 1, Gull's Crest Lagoon.**

## Sail it like you mean it

- **Trim and rudder are separate.** Steer with the rudder, tune the sail on its own, and match the boom to the wind to fill the Momentum Gauge. Sit in the green arc on the trim dial and the skiff flies.
- **The wind fights back.** Over-trim in a gust and the skiff heels. Past the warning line your cargo shifts. Past that, you capsize. Ease the sail to dump a gust, or chain gusts together for a burst of speed.
- **Your load is part of the boat.** Stow crates low and central, or stack them high and pay for it. Ballast trades speed for steadiness.
- **Weather that means it.** Calm Trades, Squall Season and Gale Surge change the wind, the swell and the mood. The barometer falls before a Siren Squall. Watch the needle, not the sky.
- **Salvage, but mind the crabs.** Winch wrecks aboard for Salvage Scrap while Tide-Jaw crabs snap at the hull. Ghost-logs and barnacle leeches wear you down, so keep the patch kit and bilge pump handy.
- **Fog banks swallow harbors.** Fire a flare to part the fog and light the pier beacon.
- **Dock gently.** Come in under 1.4 m/s and fragile crates arrive intact. A soft docking pays 10% more.

## A run

1. **Contracts.** Pick one to three jobs at the port: cargo weight, fragility, time window and a port demand multiplier.
2. **Rig and prep.** Stow crates, set ballast, patch leaks, restock flares, buy upgrades with Shell-Brass and Salvage Scrap.
3. **Voyage.** Wind lanes, swells, currents, whirlpools and fog between you and the pier.
4. **Hazards and salvage.** Squalls, wrecks, crabs, ghost-logs and leeches.
5. **Delivery.** Graded S to C on cargo condition and time, and paid in Shell-Brass.

Your long-term goal is to restore the **Outer Reef Beacon Network**: light five lighthouse islands, one season at a time. The demo includes the Highspire beacon.

## Easy to start, deep to master

New sailors can leave **Auto-Trim Assist** on and learn the wind at their own pace. Experts can switch it off and play with tacking, heel-drifting and gust chaining.

## Controls

| | PC |
|---|---|
| Rudder | A / D |
| Sail trim | Q / E |
| Bilge pump (hold) | P |
| Patch a leak (hold) | X |
| Fire a flare | F |
| Winch a wreck (hold) | G |
| Ballast | Z / C |
| Pause | Esc |

The game also has built-in touch controls (drag for rudder and sail trim, on-screen gear buttons) for a mobile release. This download is the **Windows** build.

## Good to know

- Free demo of Sector 1. A full-game unlock is planned at $4.99.
- Everything you see and hear (meshes, textures, music and sound) is generated in code. There are no imported assets.
- Built with Godot 4. The source for this demo is on GitHub: https://github.com/sethbrowngaming-rgb/Games

## How to run (Windows)

Unzip the download and run **TidebreakCourier.exe**. If Windows SmartScreen warns about an unknown publisher, choose *More info*, then *Run anyway*.

Feedback is very welcome. Tell me where the wind felt unfair and where it felt great.
"""

ITCH_META = """Title: Tidebreak Courier
Short description (100 chars): Trim the sail, read the wind, deliver the mail. A low-poly ocean survival sim. Free demo.
Kind of project: Downloadable
Release status: Prototype (or In development)
Pricing: Free (demo). Add a paid unlock later if you want one.
Genre: Simulation
Tags: sailing, survival, low-poly, simulation, singleplayer, ocean, physics, relaxing, godot, stylized
Platforms: Windows
Languages: English
Inputs: Keyboard, Touch screen
Accessibility: Auto-Trim Assist, subtitles on the walkthrough video
Community: Comments on (ask players where the wind felt unfair)
Embed: put the trailer first, then the screenshots in order
Cover image: Tidebreak-Courier-Cover-630x500.png
"""

TRAILER = """Tidebreak Courier - Official Trailer

The archipelago is out of mail. Trim the sail, read the wind and deliver the cargo before the squall hits.

Tidebreak Courier is a low-poly ocean survival sim for PC and mobile. Pilot a rickety mail skiff, match your sail to the wind to fill the Momentum Gauge, and keep the crates from shifting when a gust heels you over.

Play the free demo: {link}

In this trailer
- Trim the sail and read the wind
- Ride the gusts, and ease off before you capsize
- Outrun the squalls
- Salvage wrecks while Tide-Jaw crabs snap at the hull
- Fire a flare to light the pier through the fog
- Dock gently so fragile cargo arrives intact
- Restore the Outer Reef Beacon Network, one lighthouse at a time

Free demo on itch.io. Full game unlock planned at $4.99.

#TidebreakCourier #IndieGame #Godot #SailingGame #SurvivalGame #LowPoly #IndieDev
"""

WALK = """Tidebreak Courier - Game Walkthrough (free demo)

A narrated tour of Tidebreak Courier, a low-poly ocean survival sim: how contracts and cargo work, how to trim the sail against the wind, what makes a skiff capsize, and what the squalls, wrecks and fog banks do to a delivery run.

Play the free demo: {link}

Chapters
{chapters}

Controls: A/D rudder, Q/E sail trim, P pump, X patch, F flare, G winch, Z/C ballast.

Everything in the game (meshes, textures, music, sound) is generated in code. Built with Godot 4. Source for the demo: https://github.com/sethbrowngaming-rgb/Games

#TidebreakCourier #IndieGame #Godot #Walkthrough #SailingGame #IndieDev
"""

CHAPTER_TITLES = {
    "intro": "Welcome",
    "contracts": "Contracts at the port",
    "rig": "Rig and stow the cargo",
    "upgrades": "Upgrades",
    "depart": "Setting sail",
    "trim": "Reading the wind and trimming the sail",
    "heel": "Heel, cargo shift and capsizing",
    "weather": "Weather and the barometer",
    "hazards": "Wrecks, crabs and salvage",
    "fog": "Fog banks and flares",
    "dock": "Docking gently",
    "payout": "Payout and grades",
    "progress": "Progress and the beacon network",
    "outro": "Wrap-up",
}


def stamp(t):
    t = int(round(t))
    return "%d:%02d" % (t // 60, t % 60)


def chapters():
    p = os.path.join(ROOT, "build", "raw", "beats_walk.json")
    if not os.path.exists(p):
        return "0:00 Intro (record the walkthrough first, then re-run tools/make_copy.py)"
    beats = json.load(open(p, encoding="utf-8"))["beats"]
    lines = []
    for b in beats:
        lines.append("%s %s" % (stamp(0.0 if b["id"] == "intro" else b["t0"]), CHAPTER_TITLES.get(b["id"], b["id"])))
    return "\n".join(lines)


def write(name, text):
    with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


write("itch-description.md", ITCH)
write("itch-page-settings.txt", ITCH_META)
write("video-description-trailer.txt", TRAILER.format(link=LINK))
write("video-description-walkthrough.txt", WALK.format(link=LINK, chapters=chapters()))
print("wrote", OUT)

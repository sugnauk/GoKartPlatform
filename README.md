# Drift Hop

A single-player precision platformer about a go-kart that hops the gaps in a broken road. Tap **Space** to hop
straight ahead at any time; how far you go depends on how fast you're going. Seven short hand-authored climbs,
original pixel-art drawn in code, procedural sound, instant retries, cone scoring, local personal bests and a
built-in **level editor with shareable level codes**.

Built with **Godot 4.3** (GDScript, pure 2D, GL Compatibility renderer). It has no external assets.

## Play online

**https://sugnauk.github.io/GoKartPlatform/** — runs in a desktop browser (Chrome, Edge or Firefox), keyboard or
gamepad. Click the page once so it gets keyboard focus and sound. Personal bests and editor levels are kept in the
browser's storage.

## Run it

1. Install [Godot 4.3](https://godotengine.org/download) (standard build, not .NET). Any 4.3+ 4.x should work.
2. Either open the folder in the Godot editor (Import → select `project.godot`) and press **F5**, or run:

```bash
godot --path .
```

Useful launch flags (after `--`): `--stage=4` jumps straight into a stage, `--editor` opens the editor,
`--stage=6 --replay` plays back the recorded solution for a stage.

## Controls

| Action     | Keyboard            | Gamepad             |
|------------|---------------------|---------------------|
| Steer      | A / D or ← / →      | Left stick          |
| Accelerate | W or ↑              | Right trigger       |
| Brake      | S or ↓              | Left trigger        |
| Jump (hop) | Space               | South face button   |
| Retry      | R                   | North face button   |
| Menu/back  | Esc                 | East button / Start |

How to play: drive with W, steer with A / D, and tap **Space** to hop. The kart grips the road and goes exactly
where it points (there's no sliding). Steering eases in, so a quick tap is a fine adjustment, and when you let go
a few degrees off a straight or 45° line the kart settles onto it.

- **Hop length is speed × 0.33 s:** about 59 u at top speed, 80 u off a boost strip, shorter if you slow down.
  The speed meter (bottom left) shows your speed, and turns gold when boosted.
- **The landing marker** is always on. Green means the landing is safe; red means a gap or spikes.
- **In the air** you can steer a little (up to 6°) and brake to shorten the hop by up to about 13 u, for fine
  landings.
- **Slow down to turn tight:** the turning circle is about 26 u across at 70 u/s and 83 u at top speed.
- **Grace:** a press slightly before landing is remembered, a hop pressed just after you drive off an edge
  still counts, and landings a few units short of the road are nudged onto it.

## Stages

| # | Stage | Kind | What it asks | Bot run | Gold |
|---|-------|------|--------------|---------|------|
| 1 | Last Lap | Tutorial | Drive, two hops and a diagonal, with prompts | 5.7 s | 5.7 s |
| 2 | Broken Bend | Rhythm + technical | Hop a run of gaps, a short hop onto a pad with spikes beyond, a slow turn, then a hop along a diagonal | 8.8 s | 8.9 s |
| 3 | Switchback | Technical | Square turn pads with spikes past them: brake, turn, short precise hops | 10.6 s | 10.7 s |
| 4 | Half Donut | Speed | Full-speed gaps that need a late hop, and a big half-ring with gaps cut into it | 9.8 s | 9.9 s |
| 5 | Road Crew | Speed + hazards | A boost-strip speed gap, sweepers to time, then full-speed rhythm hops | 8.5 s | 8.5 s |
| 6 | Emergency Stop | Everything | Boost gap, crumbling rhythm pads, spiked turn pads, a sweeper and a final hop onto the red button | 9.8 s | 9.9 s |
| ★ | Detour (bonus) | Mixed | Boost gap, crumbling road and a swinging sweeper arm. Unlocks when you collect every cone in stages 1–6 | 6.5 s | 6.5 s |
| ★ | Loop the Block (community) | — | A player-made loop with a spike-split top section and a spinning arm. In Custom levels | 5.0 s | — |

The bot drives carefully, so gold is beatable with a tidy run. The stages are built by `tools/build_levels.py`.

Every stage is a **vertical climb**: you start at the bottom and finish at the top. The screen never rotates.
The camera scrolls upward with the kart and keeps it low on the screen, so you can see the climb ahead, and a
thin minimap on the right shows the whole stage. Because the kart mostly faces up the screen, left and right
steering always match the screen.

Options → Camera also offers **Chase** (the view turns with the kart) and **Fixed** (no scrolling).

### Feel and features
- **Boost strips:** a burst to 135% of top speed for 0.6 s, with flames and a whoosh. Speed gaps need one.
- **Takeoff marker:** dots show the hop's arc and a box shows where you'd land: green for safe, red for road
  missing or spikes. It's on by default; change it in Options. While airborne it updates live as you steer or
  air-brake, and the road piece you're about to land on flashes.
- **Juice:** landing squash, a lean into turns, hit-stop on crashes, a small landing kick, crumbling cliff
  pebbles and sweeper dust.
- **Sound:** a tyre squeal when you brake hard, distinct clean and edge landings, and procedural chiptune music,
  one loop per stage theme.
- **Retry loop:** a best-time ghost to race, a death counter, gold/silver/bronze medals, and a replay of every
  attempt at once when you clear a stage.
- **Themes:** kart track, suburb, roundabout district, roadworks yard and machine deck, each with its own
  scenery far below. The ending puts the broken roads back together.
- **Performance:** the static world (roads, cliffs, spikes, scenery) is rendered once into a texture per stage;
  each frame only draws the kart, hazards, cones and effects. The timer counts simulated time, which matches
  real time as long as the game keeps up (run with `--perf` to print frame cost and real vs simulated time).
- **Options:** takeoff preview, assist mode, shake, hit-stop, ghost, colour-blind hazard outlines, kart colour,
  music and effects volume, and keyboard/pad remapping. Assist widens the timing windows and runs at 85% speed;
  records are not saved while it's on. Three extra kart colours unlock with every cone.

The story runs as follows: an intro before Stage 1, the roadworks machine's reveal after Stage 1, and an
ending after Stage 6 that you can skip with Space/Enter. Records (fastest time, and best points with ties
going to the faster time) are saved to `user://progress.cfg` only when you clear a stage.

## Level editor and sharing levels

Open **Level editor** from the title screen.

- Pick a tool on the left (or press its key, 1–9, 0, Y, B, F, T) and click to place: road strip, round pad,
  L-corner, spikes, spike hub, kerb, sweeper, sweeper arm, boost strip, cone, start, finish (flag zone or big red
  button) and hint sign.
- Road pieces have a **crumble** time: the piece falls that many seconds after the kart first touches it.
- With nothing selected, you can set the theme and medal times, and use **Check level**. It warns about gaps
  too narrow to matter, or farther than a hop reaches. Selecting a road piece outlines how far a full-speed hop
  can reach from it.
- **Select** lets you click and drag. Q/E rotate, -/= resize (hold Shift for the other axis), arrow keys nudge,
  Del deletes, Ctrl+D duplicates, Ctrl+Z / Ctrl+Y undo and redo. Drag a sweeper's dots to move its waypoints.
- The faint frame shows the fixed camera. The green rings at the cursor show how far a hop carries the kart
  at top speed (outer ring) and at 120 u/s (inner ring), which helps you size gaps.
- **Test (F5)** plays the level immediately, and Esc returns to the editor.
- **Save** writes `<name>.json` to your levels folder. **Open folder** shows it.
- **Export code** copies a compact `DJK1:...` share code to the clipboard. **Import code** accepts a code or
  raw level JSON.

**To send me a level:** paste the `DJK1:` code, or attach the `.json` file, in a message. To add a shared
level to the game, drop its `.json` into `levels/bonus/`. It then shows up under Custom levels.
Promoting a level to a main stage means adding its path to `LevelIO.BUILTIN` in `scripts/level_io.gd`.

## Rebuild the web version (GitHub Pages serves `/docs`)

Install the Godot 4.3 export templates (Editor → Manage Export Templates, or extract
`web_nothreads_release.zip` into `~/.local/share/godot/export_templates/4.3.stable/`), then:

```bash
godot --headless --path . --export-release "Web" docs/index.html
```

Commit the updated `docs/` folder and push; Pages updates within a minute or two. The preset is single-threaded so
it needs no special server headers. `docs/.gdignore` stops Godot importing the build back into the project.

## Verification

```bash
godot --headless --path . -s tests/sim_tests.gd
```

This runs 55 checks against the real simulation:
- jump rules (hop any time, fresh press, jump buffer, coyote time)
- hop shape: length from speed, fixed airtime, straight flight, air steer and air brake limits
- full grip, the steering ramp, tighter turns at low speed and the straight-line assist
- spikes and sweepers, including no tunnelling at top speed; falls; landing on spikes; the landing assist
- cones (100 points once, motion preserved, restored on retry)
- determinism across resets
- crumbling road, sweeper arms, boost strips, takeoff-marker accuracy and exact ghost replay
- share-code round trips for every stage, and record keeping
- replaying the recorded keyboard-style solutions for every stage and line, including the bonus stage

The editor UI test needs a display, for example through `xvfb-run`:

```bash
godot --path . -s tests/editor_test.gd
```

It builds a level with real mouse and key events, exports a code, re-imports it and clears it.

The stages are generated by `tools/build_levels.py` (road blocks, gaps, turn pads and arcs laid out like a
turtle, plus the matching bot plan). `tests/bot_run.gd` runs those plans: a closed-loop driver that only uses
digital inputs (steer -1/0/1, like a keyboard). `robust=1` measures how many ticks early or late each hop can be
pressed and still clear; `write=1` regenerates `tests/solutions.json`. `tests/trace.gd` prints a run tick by tick,
and `tests/phase_probe.gd` shows which sweeper phases a plan survives.

## Handling values (all in `scripts/tuning.gd`)

All values are in plane units (u), where levels can be up to 1200 u wide and 2000 u tall (climbs fit the 496 u screen width) and the kart is 12 × 8 u, and seconds.
Simulation runs at a fixed 120 Hz with collision sub-steps of 3 u or less.

| Value | Tuned | Why |
|-------|-------|-----|
| `MAX_SPEED` / `ACCEL` / `BRAKE` | 180 u/s, 620 u/s², 900 u/s² | Reaches top speed in about 0.5 s; braking is sharp enough to set up a short hop |
| `COAST_DRAG` | 1.0 /s | Lifting off the throttle doesn't feel like braking |
| `STEER_RATE_SLOW` / `STEER_RATE_FAST` | 3.4 / 2.3 rad/s | Tight turns at low speed for technical pads, wider lines at top speed |
| `STEER_RAMP` | 0.10 s | Steering eases in, so a tap is a fine adjustment |
| `ALIGN_DEG` / `ALIGN_RATE` | 4° / 8 /s | Let go within 4° of a straight or 45° line and the kart settles onto it |
| (grip) | full | There's no sliding: the kart always travels where it points |
| `HOP_TIME` / `HOP_HEIGHT` | 0.33 s / 22 u | About 59 u at top speed; clears spikes (6 u), cones (8 u) and sweepers (9 u) for most of the arc |
| `AIR_STEER_DEG` | 6° | A small in-air correction for lining up a landing |
| `AIR_BRAKE` / `AIR_BRAKE_MIN` | 260 u/s² / 0.55 | Braking in the air shortens a top-speed hop by up to about 13 u |
| `JUMP_BUFFER_TICKS` / `COYOTE_TICKS` | 7 / 6 | A slightly early press, or a press just after the edge, still counts (10 / 9 in assist mode) |
| `LAND_ASSIST` | 4 u | A landing this close to road is nudged onto it (7 u in assist mode) |
| `BOOST_MULT` / `BOOST_TIME` | 1.35 / 0.6 s | A boosted hop flies about 80 u, so speed gaps need a boost |
| `OVERSPEED_DRAG` | 0.9 /s | Boost speed bleeds off gently, so it carries into the next hop |
| `KART_HIT_R` / `EDGE_TOLERANCE` | 3 u / 2 u | The hitbox matches the visible kart, with a small consistent grace on road edges |
| `KERB_H` | 3 u | Kerbs are low walls you bump off, not instant death |

Measured hop windows (how long the press can be early or late and still clear): the tutorial about 150 ms,
technical pads 80–150 ms, full-speed speed gaps 58–116 ms.

## Project layout

```
scenes/main.tscn        entry scene
scripts/main.gd         scene flow and input map
scripts/sim.gd          deterministic fixed-step simulation (drive, hop, hazards, cones)
scripts/tuning.gd       every handling value
scripts/gfx.gd          the one ground-plane projection and the pixel-art box drawing
scripts/view.gd         draws the world (roads, hazards, kart, machine, effects)
scripts/play.gd         a stage: input, HUD, retries, results, the Stage 6 payoff
scripts/editor.gd       level editor
scripts/level_io.gd     level JSON, validation, share codes
scripts/story.gd        intro, reveal and ending beats
scripts/menus.gd        title, stage select, custom levels
scripts/save.gd         personal bests
scripts/sfx.gd          procedural sound effects
levels/*.json           the stages (same format the editor writes), generated by tools/build_levels.py
tools/build_levels.py   lays out the stages and their bot plans
tests/                  verification suite, editor UI test, bot layout tools, recorded solutions
```

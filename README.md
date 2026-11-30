# Drift Hop

A single-player precision platformer about a very fast go-kart that can **only jump while drifting**.
Six short hand-authored stages, a fixed high three-quarter camera, original pixel-art drawn in code,
procedural sound, instant retries, cone scoring, local personal bests and a built-in **level editor with
shareable level codes**.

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
| Drift      | Shift               | Right bumper        |
| Jump (hop) | Space               | South face button   |
| Retry      | R                   | North face button   |
| Menu/back  | Esc                 | East button / Start |

How to play: hold **Drift** and steer to slide. The hop launches where the kart's nose points, and a landing
marker always shows where you'll land (green = safe, red = gap or spikes). Landings a few units short of the road
are nudged onto it.
Hold **Drift** and steer to slide. Steer the other way while still holding Drift to flip the slide to that side.
The longer you hold a drift, the faster you go (the fast way through turns). Tap **Jump** mid-slide to hop. The hop takes off along
your actual travel direction and curves 12° toward the drift side. While in the air, hold Drift and steer to
queue the next drift, which starts the moment you touch down.

## Stages

| # | Stage | What it teaches | Scripted clean run | Gold |
|---|-------|-----------------|------------------|------|
| 1 | Last Lap | Up a straight, a forgiving corner, then drift and hop the kerb onto the finish apron above (tutorial prompts) | 3.6 s | 3.6 s |
| 2 | Broken Bend | A zigzag climb: big spiked corners left and right, with drift-hops onto offset landings in between | 7.9 s | 7.9 s |
| 3 | Switchback | Right-left-right hop chains straight up the screen | 7.6 s | 7.6 s |
| 4 | Half Donut | Pairs of half-donuts: swing round a spiked pad, hop across, and the next pad swings you back up | 10.7 s | 10.7 s |
| 5 | Road Crew | Speed section: hit the boost strip and clear a speed gap, then sweeper timing up the climb | 5.3 s | 5.3 s |
| 6 | Emergency Stop | Speed gap, hop chain, a traffic-island half-donut pair, past a sweeper, then up onto the big red button under the machine | 7.4 s | 7.4 s |
| ★ | Detour (bonus) | Boost strip, crumbling landings and a swinging sweeper arm as a climb. Unlocks when you collect every cone in stages 1–6 | 6.7 s | 6.7 s |
| ★ | Loop the Block (community) | A player-made loop with a spike-split top section and a spinning arm. In Custom levels | 4.7 s | — |

Every stage is a **vertical climb**: you start at the bottom and finish at the top. The screen never rotates.
The camera scrolls upward with the kart and keeps it low on the screen, so you can see the climb ahead, and a
thin minimap on the right shows the whole stage. Because the kart mostly faces up the screen, left and right
steering always match the screen.

Options → Camera also offers **Chase** (the view turns with the kart) and **Fixed** (no scrolling).

### Feel and features
- **Mini-turbo:** landing straight into a queued drift, a drift held for 0.45 s or more before the hop, or a boost
  strip gives a short +10% burst, with flames and a whoosh.
- **Takeoff preview:** while drifting, dots show the hop's arc and a box shows where you'd land: green for safe,
  red for road missing or spikes. It's on by default for stages 1–2 and the editor; change it in Options. While
  airborne, the road piece you're about to land on flashes.
- **Juice:** drift sparks change colour with drift length (white, then gold once a turbo is charged, then blue).
  You also get landing squash, a lean into drifts, hit-stop on crashes, a small landing kick,
  crumbling cliff pebbles and sweeper dust.
- **Sound:** a looping tyre screech whose pitch follows the slide, distinct clean and edge landings, and
  procedural chiptune music, one loop per stage theme.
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
  at full drift speed (outer ring) and at 180 u/s (inner ring), which helps you size gaps.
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

This runs 59 checks against the real simulation:
- jump rules (fresh press, drift-before-jump on the same tick)
- mirrored ±12° hops, and different takeoff directions at different points in a drift
- the queued drift starting on the touchdown tick without changing the current hop's curve
- spikes and sweepers, including no tunnelling at top speed; falls; landing on spikes
- cones (100 points once, motion preserved, restored on retry)
- determinism across resets
- share-code round trips for all six stages
- record keeping
- mini-turbo, air nudge, crumbling road, sweeper arms, boost strips, takeoff-preview accuracy and exact ghost replay
- replaying the recorded keyboard-style solutions for every stage and line, including the bonus stage

The editor UI test needs a display, for example through `xvfb-run`:

```bash
godot --path . -s tests/editor_test.gd
```

It builds a level with real mouse and key events, exports a code, re-imports it and clears it.

`tests/bot_run.gd` is the layout tool used to tune the stages. It's a closed-loop driver that only uses digital
inputs (steer -1/0/1, like a keyboard). With `robust=1 adapt=1` it sweeps every hop's timing to measure the
takeoff window, allowing the player to correct on the following hops.

## Handling values (all in `scripts/tuning.gd`)

All values are in plane units (u), where levels can be up to 1200 u wide and 2000 u tall (climbs fit the 496 u screen width) and the kart is 12 × 8 u, and seconds.
Simulation runs at a fixed 120 Hz with collision sub-steps of 3 u or less.

| Value | Tuned | Why |
|-------|-------|-----|
| `MAX_SPEED` / `ACCEL` / `BRAKE` | 180 u/s, 620 u/s², 900 u/s² | About 25% slower than the first version. Reaches top speed in about 0.5 s; braking is useful without being abrupt |
| `COAST_DRAG` | 1.0 /s | Lifting off the throttle doesn't feel like braking |
| `STEER_RATE` / `STEER_RAMP` | 2.5 rad/s / 0.12 s | Calmer steering that eases in instead of snapping to full lock |
| `GRIP` | 22 /s | No unwanted sliding outside a drift |
| `DRIFT_TURN_RATE` / `TIGHT` / `WIDE` | 3.2 / 4.0 / 2.3 rad/s | Steadier arcs, about a 47 u radius, so a half-donut fits on a 58 u pad |
| `DRIFT_GRIP` | 9 /s | Less lag between nose and travel, so the drift goes where it points |
| `DRIFT_SPEED_FRAC` | 1.0 | A drift keeps full speed, so every hop from a drift has full reach |
| `DRIFT_BUILD` / `DRIFT_BUILD_DELAY` / `DRIFT_MAX_FRAC` | 45 u/s² / 0.35 s / 1.15 | Hold a drift past 0.35 s and it keeps gaining speed, up to 15% over top speed (shown on the speed meter), so drifting is the fast way through turns. A 90° turn takes 0.48 s drifting versus 0.69 s with normal steering. Quick flicks don't build, so hop chains stay predictable |
| `OVERSPEED_DRAG` | 0.9 /s | Extra drift speed bleeds off gently after the drift, so it carries into the next straight or hop |
| `DRIFT_FLIP_STEER` / `DRIFT_FLIP_KICK_DEG` | 0.6 / 8° | Steering firmly the other way mid-drift flips the slide to that side, keeping speed and charge. A light counter-steer just widens the arc |
| `DRIFT_ENTRY_KICK_DEG` | 5° | A calmer drift entry that's still visible |
| `HOP_TIME` | **0.33 s** (from 0.25) | Gives about 59 u at drift speed (180 u/s), enough to clear a visible gap off a half-donut pad |
| `HOP_HEIGHT` | 22 u | Clears spikes (6 u), cones (8 u) and sweepers (9 u) for most of the arc |
| `HOP_CURVE_DEG` | 12° | Unchanged. Locked at takeoff, applied evenly through the hop |
| `AIR_ALIGN` | 0.12 per tick | The nose swings to the travel direction in the air, so landings continue along the arc |
| `JUMP_BUFFER_TICKS` / `COYOTE_TICKS` | 7 / 6 | A slightly early press, or a press just after the edge, still counts |
| `HOP_ALONG_NOSE` | true | The hop launches where the kart points, not along the slide, so what you see is where you go |
| `LAND_ASSIST` | 6 u | A landing this close to road is nudged onto it instead of falling |
| `BOOST_MULT` / `BOOST_TIME` | 1.35 / 0.6 s | Boost strips power the speed sections: a boosted hop flies about 80 u against 58 u normally, so speed gaps need a boost |
| `KART_HIT_R` / `EDGE_TOLERANCE` | 3 u / 2 u | The hitbox matches the visible kart, with a small consistent grace on road edges |
| `TURBO_MULT` / `TURBO_TIME` / `TURBO_DRIFT_TIME` | 1.10 / 0.35 s / 0.45 s | Longer drifts and chained landings give a little more speed, so a bigger jump. Stages are laid out with it |
| `AIR_NUDGE_DEG` | 2.5° | Steer without Drift in the air for a tiny correction. The locked 12° curve is unchanged |
| `DRIFT_RECOVER_TIME` | 0.10 s | Grip blends back after a drift instead of snapping |
| `KERB_H` | 3 u | Kerbs are low walls you bump off, not instant death. This makes the tutorial forgiving |

Measured takeoff windows with keyboard-style input, at about 2.6° of travel per tick in a held drift:
Half Donut about 24°, the Switchback chain 14–24° per hop, the Road Crew sweeper-and-gap hop 11 ticks,
and the Emergency Stop chain 10–20° per hop.

## Project layout

```
scenes/main.tscn        entry scene
scripts/main.gd         scene flow and input map
scripts/sim.gd          deterministic fixed-step simulation (drive, drift, hop, hazards, cones)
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
levels/*.json           the six stages (same format the editor writes)
tests/                  verification suite, editor UI test, bot layout tools, recorded solutions
```

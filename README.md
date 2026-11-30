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

How to play: hold **Drift** and steer to slide. Tap **Jump** mid-slide to hop. The hop takes off along
your actual travel direction and curves 12° toward the drift side. While in the air, hold Drift and steer to
queue the next drift, which starts the moment you touch down.

## Stages

| # | Stage | What it teaches | Scripted clean run | Gold |
|---|-------|-----------------|------------------|------|
| 1 | Last Lap | Take a forgiving corner, then drift and hop the inside kerb onto the finish apron (tutorial prompts) | 2.0 s | 2.0 s |
| 2 | Broken Bend | Two spiked bends: drift round them wide, or cut across and hop to the offset landings | 3.4 s wide / 2.9 s cut | 2.9 s |
| 3 | Switchback | Right, left, right chain, a drift U-turn, then a shorter left-right chain back | 3.9 s | 3.9 s |
| 4 | Half Donut | Two half-donuts round spiked pads, each ending in a hop to the next strip | 4.4 s | 4.4 s |
| 5 | Road Crew | Hop a sweeper and the gap in one jump (fast) or take the wide line for cones, then a second sweeper | 3.8 s fast / 4.1 s wide | 3.8 s |
| 6 | Emergency Stop | Chain onto a spiked traffic island, half-donut, past a sweeper, and land on the big red button | 3.6 s | 3.6 s |
| ★ | Detour (bonus) | Boost strip, crumbling landings and a swinging sweeper arm. Unlocks when you collect every cone in stages 1–6 | 3.6 s | 3.4 s |

Every stage fits one fixed camera frame. At this speed that keeps clean runs short, between 2 and 4.5 s.

### Feel and features
- **Mini-turbo:** landing straight into a queued drift, a drift held for 0.45 s or more before the hop, or a boost
  strip gives a short +10% burst, with flames and a whoosh.
- **Takeoff preview:** while drifting, dots show the hop's arc and a box shows where you'd land: green for safe,
  red for road missing or spikes. It's on by default for stages 1–2 and the editor; change it in Options. While
  airborne, the road piece you're about to land on flashes.
- **Juice:** drift sparks change colour with drift length (white, then gold once a turbo is charged, then blue).
  You also get landing squash, a lean into drifts, hit-stop on cones and crashes, a small landing kick,
  crumbling cliff pebbles and sweeper dust.
- **Sound:** a looping tyre screech whose pitch follows the slide, distinct clean and edge landings, and
  procedural chiptune music, one loop per stage theme.
- **Retry loop:** a best-time ghost to race, a death counter, gold/silver/bronze medals, and a replay of every
  attempt at once when you clear a stage.
- **Themes:** kart track, suburb, roundabout district, roadworks yard and machine deck, each with its own
  scenery far below. The ending puts the broken roads back together.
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

This runs 51 checks against the real simulation:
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

All values are in plane units (u), where the play area is 496 × 328 u and the kart is 12 × 8 u, and seconds.
Simulation runs at a fixed 120 Hz with collision sub-steps of 3 u or less.

| Value | Tuned | Why |
|-------|-------|-----|
| `MAX_SPEED` / `ACCEL` | 240 u/s, 1000 u/s² | About 0.35 s to top speed, so a short runway is enough |
| `GRIP` | 22 /s | No unwanted sliding outside a drift |
| `DRIFT_TURN_RATE` / `TIGHT` / `WIDE` | 4.2 / 5.4 / 3.0 rad/s | About a 45 u radius, so 180–200° fits on a 58–62 u pad; a quick flick on a strip still works |
| `DRIFT_GRIP` | 7 /s | The travel direction lags the nose by about 35°, so the slide reads clearly |
| `DRIFT_SPEED_FRAC` | 1.0 | A drift keeps full speed, so every hop from a drift has full reach |
| `DRIFT_ENTRY_KICK_DEG` | 9° | Drift entry is instant and visible |
| `HOP_TIME` | **0.33 s** (from 0.25) | At 0.25 s a hop covered only about 55 u, less than the pad radius plus a readable gap, so the half-donut exit could not cross a visible gap. 0.33 s gives about 78 u at drift speed |
| `HOP_HEIGHT` | 22 u | Clears spikes (6 u), cones (8 u) and sweepers (9 u) for most of the arc |
| `HOP_CURVE_DEG` | 12° | Unchanged. Locked at takeoff, applied evenly through the hop |
| `AIR_ALIGN` | 0.12 per tick | The nose swings to the travel direction in the air, so landings continue along the arc |
| `JUMP_BUFFER_TICKS` / `COYOTE_TICKS` | 4 / 3 | A slightly early press, or a press just after the edge, still counts |
| `KART_HIT_R` / `EDGE_TOLERANCE` | 3 u / 2 u | The hitbox matches the visible kart, with a small consistent grace on road edges |
| `TURBO_MULT` / `TURBO_TIME` / `TURBO_DRIFT_TIME` | 1.10 / 0.35 s / 0.45 s | Rewards chaining and long drifts without breaking the normal lines (stages are laid out with it) |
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

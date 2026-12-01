# Onboarding prompt for Claude

Paste the section below into a new Claude Code session that's working on this repository.

---

You're joining development of **Drift Hop**, a single-player precision platformer built in **Godot 4.3** with
GDScript. A go-kart hops the gaps in a broken road; hop length comes from speed. The repository is `sugnauk/GoKartPlatform`; the working branch,
which is also the default, is `claude/nifty-euler-95df9z`. The game is published with GitHub Pages from the `/docs`
folder at https://sugnauk.github.io/GoKartPlatform/.

Before changing anything, read `README.md` (controls, stages, handling values, verification) and then the files
below. Keep changes consistent with the rules in this prompt.

## The game in one paragraph
You drive a go-kart up vertical "climb" stages made of broken road scraps floating above a town. The kart has
full grip (no sliding) and steering that eases in; it turns tighter at low speed. Tap **Jump** (Space) at any
time to hop straight ahead for a fixed 0.33 s, so hop length is speed × 0.33 s (59 u at top speed, 80 u off a
boost strip). In the air you can steer up to 6° and brake to shorten the hop. A landing marker is always on.
There's no drift: it was removed at the owner's request. The hazards are:
- spikes and kerbs (kerbs are low walls);
- sweepers that patrol a path, and rotating sweeper arms;
- crumbling road and boost strips.

Cones are worth 100 points each. The six story stages run from a kart-track tutorial to landing on a giant roadworks
machine's emergency stop button. There's a bonus stage, and community levels live in `levels/bonus/`. A built-in
level editor exports shareable `DJK1:` codes.

## Architecture (`scripts/`)
- **`sim.gd` (`class_name Sim`)**: the deterministic, fixed-step simulation (120 Hz, `DT = 1/120`). It has no
  rendering and no input reading. `step(inp)` takes `{steer, throttle, brake, jump}`, with jump held; the
  sim detects a fresh press itself.
  - It covers driving (full grip, steering ramp, straight-line assist), the hop, air steer and air brake,
    coyote time, the jump buffer and the landing assist.
  - Collisions are road support (a footprint of 4 corners plus the centre, with a small tolerance) and hazards
    (three hit circles along the kart, with a height check against hop height `z`).
  - It also handles cones, crumbling road, boosts, sweepers and arms.
  - `reset()` restores everything from the level data.
  - `events` is a per-step list (`hop`, `land`, `assist`, `cone`, `crash`, `fall`, `clear`, `turbo`, ...) that
    drives sound and effects. `predict_hop()` powers the takeoff preview.
  - **Never break determinism.** Ghosts, replays, recorded solutions and tests all rely on identical inputs giving
    identical results.
- **`tuning.gd` (`class_name T`)**: every handling value, as `static var`s. Change the feel here, then re-verify
  the stages (see below).
- **`gfx.gd` (`class_name Gfx`)**: the single three-quarter projection, plus box, prism, cone and tooth drawing.
  - Formula: `screen = anchor + ((p - cam_pos).rotated(-cam_rot) * (1, KY) - (0, z*KZ)) * S`.
  - Camera state is static (`cam_pos`, `cam_rot`, `anchor`), so every drawing callback must set it first
    (`view.apply_camera()` or `Gfx.set_fixed()`).
  - Face visibility and lighting use `view_normal()`.
  - `climb_target()` holds the climb camera's clamp maths.
- **`view.gd`**: draws a `Sim` in a 640×360 pixel `SubViewport`, scaled 2× with nearest filtering.
  - Camera modes: **climb** (the default; upright and scrolling up with the kart), **chase** (rotating) and
    **fixed** (editor, menus, story).
  - **Performance rule:** in climb and fixed modes the static world (roads, cliffs, spikes, scenery) is rendered
    **once** into a cached texture. A second copy of the view runs with `layer_mode = "static"` inside a
    `SubViewport` with `UPDATE_ONCE`. The live `_draw_fast()` only draws moving things.
  - **Anything static that you add must go in `_draw_static()`. Don't add per-frame work to the static parts.**
    The old full-redraw path (`_draw()` body) is still used for chase mode, the story re-assembly and the editor.
- **`play.gd`**: one stage screen.
  - Reads input and steps the sim in `_physics_process`; handles the HUD, retries, results, medals and deaths.
  - Records ghosts to `user://ghosts/` and runs the every-attempt replay.
  - Runs the Stage 6 machine payoff.
  - Debug flags (after `--` on the command line): `--stage=N`, `--replay`, `--line=fast`, `--shots=ticks`,
    `--out=dir`, `--perf`.
- **`main.gd`**: scene flow and the input map (actions are created in code). `menus.gd` holds the title, stage
  select, custom levels and options. `story.gd` holds the intro, reveal and ending.
- **`editor.gd`**: the level editor (tools, properties, undo, pan, test-play, check, export and import codes).
- **`level_io.gd` (`LevelIO`)**:
  - Loads levels and lists them: `BUILTIN` for stages 1–6, `BONUS_STAGE`, and the `levels/bonus/` folder.
  - Holds the medal maths.
  - **`validate()` is a whitelist.** A new level field must be added there, or it's silently dropped on load.
  - Share codes are `DJK1:` followed by base64 of gzipped JSON.
- **Smaller pieces:**
  - `geom.gd`: shape polygons (`rect`, `disc`, `L`, `poly`) and point tests.
  - `options.gd`: settings, assist mode, key remapping.
  - `save.gd`: personal bests in `user://progress.cfg`.
  - `sfx.gd` and `music.gd`: all audio is procedural, generated in code; the music is built a little each frame.
  - `bot.gd` and `solutions.gd`: the test driver, and input-script encoding.

## Levels
These are JSON files in `levels/`, in plane units, with the kart 12 × 8 u:
- `pieces`: road shapes. Optional `style` (road, track, apron, pad, button) and optional `crumble` in seconds.
- `spikes`: `style` is `spikes` or `kerb`.
- `sweepers`: path ping-pong or loop, or `type: "arm"`.
- `cones`, `boosts`, `prompts`, `start`, `finish` (flag rectangle or button disc).
- `targets`: gold, silver and bronze seconds.
- `theme`; `decor: "machine"` and `decor_at`.

The story stages are vertical climbs, at most about 480 u wide (the screen is 496 u wide) and up to about 1100 u
tall.

## Tooling and verification
Godot isn't preinstalled. Download the 4.3 Linux build. Exporting to the web also needs the 4.3 export templates;
only `web_nothreads_release.zip` is required, in `~/.local/share/godot/export_templates/4.3.stable/`.

After cloning or adding scripts, run this once to build the class cache:

```bash
godot --headless --path . --editor --quit
```

Then:
- **`tests/sim_tests.gd`**: 55 headless checks covering the rules, determinism, codes, records and every stage's
  recorded solution.

```bash
godot --headless --path . -s tests/sim_tests.gd
```

- **`tests/editor_test.gd`** needs a display (for example `xvfb-run`). It drives the real editor with
  mouse and key events.

```bash
xvfb-run godot --path . -s tests/editor_test.gd -- <out_dir>
```

- **`tools/build_levels.py`** generates the story stages (`levels/01..07`) and their bot plans in
  `tests/plans.json`. Stages are laid out with a small turtle (`Course`: `road`, `gap`, `turn`, `arc`), so gaps
  and pads are exact. Edit stages there, not in the JSON. Medal times come from `BOT_TIMES`.
- **`tests/bot_run.gd`**: runs the closed-loop bot plans in `tests/plans.json`. The bot uses keyboard-style digital
  inputs only.
  - `robust=1` shifts each hop earlier and later, tick by tick, and prints the window in ticks and ms. Aim for
    150 ms or more early on and no less than about 60 ms late in the game.
  - `write=1` regenerates `tests/solutions.json`. Do this after **any** handling or level change, because the sim
    tests replay those solutions.
  - Plan steps are `go` (with `speed`, and `hop` + `dir` to hop along a line), `slow`, `face`, `hold`, `keep` and
    `wait_clock`.
- **`tests/trace.gd`** prints a plan's run tick by tick; **`tests/phase_probe.gd`** shows which phases of a sweeper
  a plan survives (pick the middle of the longest run).
- **Screenshots:**

```bash
xvfb-run godot --path . --audio-driver Dummy -- --stage=3 --replay --shots=300 --out=<dir>
```

  Look at the images before claiming a visual change works.

## Rebuild and publish the web version
```bash
godot --headless --path . --export-release "Web" docs/index.html
```

The export is single-threaded, so it needs no special server headers. `docs/.gdignore` stops Godot importing the
build, and `docs/.nojekyll` must stay. Commit `docs/` and push; Pages redeploys in about a minute. You can check the
deploy with:

```bash
gh api repos/sugnauk/GoKartPlatform/actions/runs
```

## History and preferences (from the project owner's feedback)
- **Feel:** a precision platformer (Super Meat Boy pace) with readable, fair jumps.
- **Speed:** the kart was too fast, so it's now 180 u/s with calmer steering.
- **Camera:** a fixed camera made steering feel flipped when facing down or left. A rotating chase camera fixed that
  but didn't feel like a platformer. The owner chose **vertical climbs with an upright scrolling camera**. Keep
  stages climbing upward.
- **Control feel:** the owner found drifting out of control and frustrating, and asked for it to go. **Drift is
  removed**: there's no Drift button, hops work any time and go straight along the nose, steering has full grip.
  Precision comes from speed control (brake for short hops), the always-on landing marker, a little air steer
  and air brake, and small grace windows (jump buffer, coyote time, a 4 u landing assist).
- **Maps:** each stage leans either **technical** (small pads, spikes past turn pads, fine hops and exact
  landings) or **speed** (long run-ups, gaps that need full speed or a boost, hop-timing at the edge), on a
  clear difficulty curve. Think "2.5D Trackmania": speed sections, tower-climb puzzles and hazard sections mixed.
- **Performance:** web performance matters. The owner reported lag and a slow timer, both fixed by the static cache
  and by not pausing the simulation on cones. The timer counts simulated time, so anything that stalls the sim, or
  makes frames slow, makes the timer wrong.
- **Community levels:** the owner sends levels as `DJK1:` codes. Decode one with `LevelIO.parse_any` and save it in
  `levels/bonus/`. If it needs changes to be clearable, prefer leaving it unchanged; otherwise list every change.

## Working rules
- Keep the simulation deterministic and independent of rendering. Put new tunables in `tuning.gd`.
- After changing handling or levels, re-run `bot_run` (with `write=1`), `sim_tests` and the editor test. Report the
  per-stage times and the narrowest hop windows.
- Check that web performance doesn't regress. Run `--stage=N --replay --perf` before and after: average frame
  cost and the ratio of simulated to real time should stay at 1.000.
- Be honest in reports about what you couldn't verify by hand, such as feel, audio and camera comfort.

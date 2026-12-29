# Ski You Later

A downhill against the clock. Skiers start one at a time from the hut, and the
gap to the leader shows at four intermediate times.

Open this folder in Godot 4.8-stable and press F5.

Controls: A/D or left stick steer, W or right trigger tuck and push, S or left trigger brake,
Space or A/Cross jump (also skips the other skiers' runs), R restart, Esc pause and settings.

## Rules

- Twelve starters, you wear bib 8. You see the end of the run before yours, ski,
  and then see the finishes of those after you.
- Both skis pass between the two poles of every gate. A missed gate ends the run
  on Normal and Hard and costs 3 seconds on Easy.
- Hitting the net, a rock or a tree at speed ends the run. Brushing it costs time.
- R starts a new try in the time trial. The other modes have no restart.

## Modes

| Mode | What happens |
| --- | --- |
| Single race | One course, three runs. Everybody's best time counts. |
| Time trial | Alone against the course record, as often as you like. |
| Competition | All seven courses, one run each. Points 100, 80, 60, 50, 45, 40, 36, 32, 29, 26, 24, 22. Out = 0 points. The first three get a cup. |

`race/session.gd` holds these rules and all standings. The course record starts
as an invented time (`record_*` in `data/tracks`). A faster time by you or a
rival, in any mode, replaces it. A competition is saved after every race, so
you can leave and continue later. Leaving during a race means skiing that race
again. Records, cups and the competition are in `user://ski_you_later.cfg`.

## Menus

`ui/look.gd` holds the colours, type and shapes of every screen. The pictures in
`ui/art` are taken in the game itself. After changing a course, make new ones:

    godot --path . --resolution 1600x900 --fixed-fps 20 res://tools/postcards.tscn -- out=/tmp only=mesa

`tests/menu_tour.tscn` saves a picture of every page. `tests/flow.tscn` plays all
three modes by pressing the real buttons (run it headless, `--fixed-fps 60`).

## How the skiing works

A turn needs edge, and edge takes about half a second to build, so start turns
before the gate. The snow can only hold so much: the grip bar shows how much is
used, and past the white line the skis skid, which costs speed and runs wide.
Standing up holds about half as much again as a full tuck. All numbers are in
`skiers/ski_physics.gd` and the "Edging" group of `skiers/player_skier.gd`.

The racer jumps out of the hut and skates up to speed by itself; the numbers are
`LAUNCH_*` in `ski_physics.gd`, and rivals use the same ones.

## Sense of speed

| Part | Where |
|---|---|
| Motion blur (scenery smears, racer stays sharp) | `SHUTTER` in `race/motion_blur.gd`; players change it with "Speed blur" in Settings |
| Wider, lower, closer view at speed, camera falling behind on acceleration, shake | `skiers/chase_camera.gd` |
| Loose snow in the air and on the ground, fir twigs, earlier tracks | `skiers/speed_flecks.gd`, `track/track_props.gd`, `shaders/snow.gdshader` |

## How the racer moves

There are no animation files. `skiers/skier_visual.gd` runs every joint on
springs that are fed by the skiing: `animate()` gets a `Motion` each tick.
None of it changes the skiing itself.

| Movement | Fed by | Where to tune |
| --- | --- | --- |
| Legs lead a turn, hips and shoulders follow | Edge angle | `_legs`, `_trunk` |
| Knees fold between turns, over bumps and on landing | Push of the snow | `_squat`, `depth` |
| Hands and poles swing on, reach forward into a new turn | Acceleration | `_hand_springs`, `_pole_springs`, `tap` |
| Head turns to the next gate | Course | `Motion.look` |
| Knees up and arms out in the air | Jump | `_air` |
| Cheering, hanging the head, falling | End of the run | `Motion.cheer`, `sulk`, `tumble()` |

A spring's first number is its speed, the second its damping: lower damping
swings longer. `tests/motion_view.tscn` saves a sheet of 60 pictures of a
made-up run: `godot --path . --resolution 480x480 res://tests/motion_view.tscn -- out=/tmp/motion.jpg every=10`

## Colours

The Colours page dresses the player: suit, panels, helmet, gloves and poles,
boots, skis and skin. Choices are kept in `Game.player_colors` and saved with the
racer. The choices on offer are `PAINT_COLORS` in `ui/main_menu.gd`. Rivals keep
the colours of `data/competitors.gd`. The mesh's vertex colour (green) says which
piece of equipment a point belongs to; `tools/build_racer_mesh.gd` writes it.

## Setting a course

`track/course.gd` places the gates, works out the fast line and draws the blue
lines from the settings in `data/tracks/*.tres`:

| Setting | Effect |
|---|---|
| `gate_spacing`, `gate_offset`, `gate_width` | Rhythm, how far you swing out, how narrow the opening is |
| `slope_deg`, `grip` | Speed, and how much of it the snow lets you turn |
| `sections` | Named passages with their own slope, swing, side tilt and gate spacing |

Rivals obey the same limits. `race/cpu_run.gd` works out each run in advance and
`autoload/game.gd` sets their skill for each difficulty.

Skies, snow, rock and fir trees come from photographs and scans; sounds are
AI-generated. Sources and licences are in `CREDITS.md`. The racers are sculpted
and painted by the scripts in `tools/racer`. Spectators and buildings are still
simple shapes. Track settings are in `data/tracks/*.tres`.

To change a sky, set `sky_texture` (sharp, for the camera), `sky_light` (small
HDR, for lighting) and `sky_sun_deg` (where the sun is in the photo).

## Automated race

    godot --headless --fixed-fps 60 --path . res://tests/bot_race.tscn -- track=0 mode=finish difficulty=1

`mode` can be `finish`, `miss`, `net` or `wander`. `care=9` never brakes for a turn, `keys=1`
steers like a person on a keyboard. After changing a track, check that `care=0.85` finishes. Add `trace=15` to print the player's state every 15 ticks.

Close-ups of the racer: `godot --path . res://tests/racer_view.tscn -- out=/tmp/racer`

## Light and shading

| Effect | Desktop (Forward+) | Browser (Compatibility) | Where to tune it |
|---|---|---|---|
| Ambient occlusion | SSAO on Medium and High | SSAO on Medium and High | `track/track_mood.gd` |
| HDRI sky | HDR photo lights the scene and brightens the visible sky | Same | `shaders/photo_sky.gdshader` |
| Soft shadows | Softer with distance, on Medium and High | Even blur | `sun_size_deg` in each track |
| Subsurface scattering | Screen-space scattering plus wrapped light | Wrapped light only | `scatter` in `snow.gdshader` and `racer_gear.gdshader` |

Compare with an effect off:
`godot --path . res://tests/racer_view.tscn -- out=/tmp/a off=ao` (also `soft`, `scatter`, `hdr`)

Graphics start on Medium. Change them under Settings in the menu or pause screen.

Tested by script on Linux in Godot 4.8-stable. Not yet played by hand, and not profiled on a real GPU.

## Depth maps

White is high, black is deep. The shaders walk along the view ray until it dips
under the surface, so bumps hide what lies behind them, and walk a little towards
the sun to give them a shadow. Shared code: `shaders/relief.gdshaderinc`.

| Surface | How | Where to tune it |
|---|---|---|
| Snow, groomer grooves, rock | Full walk and sun shadow, up to 24 m away | `snow_depth`, `drift_depth`, `piste_depth`, `groove_depth`, `rock_depth`, `relief_reach` in `snow_surface.gdshaderinc` |
| Timber, masonry, shingles | Full walk and sun shadow, up to 60 m away | `depth` in `TrackProps._building()` |
| Ski tracks | Rounded channel worked out in the shader | `depth` in `ski_groove.gdshader` |
| Firs | Three tries, darker between the branches | `crown_depth` in `tree_card.gdshader` |
| Racers | Three tries, a few millimetres | `relief_depth` in `racer_suit.gdshader` and `racer_gear.gdshader` |
| Mountains | Slopes from the erosion map, shading only: too far away for more | `mountain.gdshader` |
| Birches, spectators | Height worked out in the shader, light only | `birch.gdshader`, `crowd.gdshader` |

Flags, nets, boards, poles, steel and ice are left flat, as they are in real life.
The number of steps follows the graphics quality: `relief_steps` in
`autoload/settings.gd`. 0 switches the walks off.

Rebuild the maps with `tools/depth/make_depth.py`. Look at them up close, and with
`steps=0` to compare: `godot --path . res://tests/depth_view.tscn -- out=/tmp/depth`

## Mist

Banks of mist lie on each course and drift with the wind. `shaders/fog_banks.gdshaderinc`
says where they are; two renderers draw them (`track/valley_fog.gd` picks one):

- Desktop, Medium and High: Godot's volumetric fog, with light and shadow in it.
- Browser, and desktop on Low: `shaders/fog_march.gdshader`, a pass over the whole
  screen that adds up the mist along each view ray. No shafts of light there,
  because Godot's volumetric fog only exists in Forward+. Its samples lie on fixed
  shells and are joined up smoothly. Do not add dithering: that showed as lines.

Per course, in `data/tracks/*.tres`: `mist_density`, `mist_height`, `mist_cover`.
Look at it with `res://tests/fog_view.tscn -- track=1 at=500 out=/tmp/fog`
(`mist=0` leaves it out).

## Snow that gives way

`track/snow_patch.gd` lays a fine mesh over the piste around whoever is on camera.
Its bumps are real geometry. The skis press trenches into it and push up banks:
deeper under load, wider when skidding. A small viewport paints the trenches from
above (`ski_press.gdshader`); `snow_dense.gdshader` lifts and lights the snow.

- For the eye only. Skiing still uses the smooth terrain, so bumps and trenches
  do not affect handling or times.
- Only on the piste, and only the last 13 metres or so. Beyond that the flat ski
  tracks take over.
- Tuning: `FINENESS`, `WINDOW` and `_point()` in `snow_patch.gd`, `lump_height` in
  `snow_surface.gdshaderinc`.

`skiers/snow_burst.gd` throws up snow at the start, landings, gate poles, stumbles
and crashes. Strengths are set in `race/race.gd`, at each call of `_throw_snow()`.

## Moving light

- Clouds cast drifting shadows on the snow and the mountains. The sum lives twice,
  in `shaders/cloud_shadow.gdshaderinc` and `TrackMood._cloud_at()`: keep them equal.
  The sun lamp is dimmed by the shade at the camera, for everything else.
  Per course: `cloud_shadows`, 0 switches them off.
- The aurora lights the snow and changes colour: `aurora_light`.
- The sun itself stays put, because it has to match the photographed sky.

## Mountains

The far mountains are one landscape of 8 by 8 km, grown by an erosion simulation
(`tools/mountains/make_mountains.py`): rock rises while water cuts it away. Every
course looks at another side of it, set by `terrain_seed`.

- `TrackProps._build_backdrop()` cuts the mesh from it. `HEIGHT`, `RISE` and `DEPTH`
  there set how high and how close the peaks stand.
- `shaders/mountain.gdshader` adds the finer gullies, snow where it is not too
  steep, forest below `tree_line`, and the shadows peaks throw on each other.
- `haze` is the air in front of them. More of it makes them paler, so go easy.
- Roughness comes from the photographed rock (alpha of `rock.png` and `strata.png`,
  packed by `tools/depth/pack_rough.py`), with ice in the gullies.

## Minimap

`ui/mini_map.gd` draws the whole course with an arrow for whoever is on camera.
Swings are drawn wider than they are. It shares its drawing with the menu's map.

## Shadows

Four cascaded shadow maps. The first covers only the racer and the fresh tracks.
Splits: `track/track_mood.gd`. Atlas size per quality: `autoload/settings.gd`.

## Browser version

https://248mgcjr5f-gif.github.io/ski-you-later/ serves the root of the `gh-pages`
branch. After a new web export, copy its files there and push; GitHub does the rest.

The same project also runs in a browser. There it uses the Compatibility
renderer, so it has no volumetric fog, no subsurface scattering and simpler
shadows. The desktop version still uses Forward+.

1. Install the Web export template (Editor > Manage Export Templates).
2. Project > Export > Web > Export Project, to a folder outside this project.
3. `python3 web/pack.py <that folder>` stores the game data in a file type that
   artifact pages can serve. `web/shell.html` expects this step.

Phones get on-screen buttons from `ui/touch_controls.gd`. Window shape, text
size and 3D resolution are handled by `_fit_browser()` in `autoload/settings.gd`.

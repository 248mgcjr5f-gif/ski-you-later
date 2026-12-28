# Fly to the Ski

Open this folder in Godot 4.8-stable and press F5.

Controls: A/D or left stick steer, W or right trigger tuck and push, S or left trigger brake,
Space or A/Cross jump, R restart, Esc pause and settings.

Skies, snow, rock and fir trees come from photographs and scans; sounds are
AI-generated. Sources and licences are in `CREDITS.md`. The racers are sculpted
and painted by the scripts in `tools/racer`. Spectators and buildings are still
simple shapes. Track settings are in `data/tracks/*.tres`.

To change a sky, set `sky_texture` (sharp, for the camera), `sky_light` (small
HDR, for lighting) and `sky_sun_deg` (where the sun is in the photo).

## Automated race

    godot --headless --fixed-fps 60 --path . res://tests/bot_race.tscn -- track=0 mode=finish difficulty=1

`mode` can be `finish`, `crash`, `graze`, `jump` or `wander`. Add `trace=15` to print the player's state every 15 ticks.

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

## Browser version

The same project also runs in a browser. There it uses the Compatibility
renderer, so it has no volumetric fog, no subsurface scattering and simpler
shadows. The desktop version still uses Forward+.

1. Install the Web export template (Editor > Manage Export Templates).
2. Project > Export > Web > Export Project, to a folder outside this project.
3. `python3 web/pack.py <that folder>` stores the game data in a file type that
   artifact pages can serve. `web/shell.html` expects this step.

Phones get on-screen buttons from `ui/touch_controls.gd`. Window shape, text
size and 3D resolution are handled by `_fit_browser()` in `autoload/settings.gd`.

# Fly to the Ski (graybox project)

Open this folder in Godot 4.8-stable and press F5.

Controls: A/D or left stick steer, W or right trigger tuck and push, S or left trigger brake,
Space or A/Cross jump, R restart, Esc pause and settings.

Everything you see and hear is generated placeholder art and sound. Track settings are in `data/tracks/*.tres`.

## Automated race

    godot --headless --fixed-fps 60 --path . res://tests/bot_race.tscn -- track=0 mode=finish difficulty=1

`mode` can be `finish`, `crash`, `graze`, `jump` or `wander`. Add `trace=15` to print the player's state every 15 ticks.

Graphics start on Medium. Change them under Settings in the menu or pause screen.

Tested by script on Linux in Godot 4.8-stable. Not yet played by hand, and not profiled on a real GPU.

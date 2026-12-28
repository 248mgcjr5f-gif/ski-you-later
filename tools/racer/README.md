# How the racer is made

The racer is sculpted and painted by these scripts. No downloaded model,
scan or texture is used. You only need them to change the design.

    pip install bpy==5.3.1 xatlas scipy scikit-image pillow numpy
    export OUT=/some/folder
    python bake.py 2048 suit     # body, race suit and start bib zones
    python bake.py 2048 gear     # face, helmet, goggles, gloves, boots, skis, poles
    python prints.py             # bib numbers and knit pattern (needs the Inter font)

Copy the .png files to `assets/skier/`, then build the skinned mesh:

    godot --headless --path . -s tools/build_racer_mesh.gd -- /some/folder

- `rig.py`: the joints. `skiers/skier_visual.gd` holds the same maths for the
  game. Change both together.
- `body.py`, `gear.py`: the shapes. `paint.py`: the materials and markings.
- `bake.py`: turns shapes into meshes and texture maps.

Colour maps keep their mask in the alpha channel from 0.25 up, because image
importers throw away the colour of fully transparent pixels.

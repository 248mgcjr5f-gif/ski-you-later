"""Turns a Godot web export into files an artifact page can serve.

1. In Godot: Project > Export > Web > Export Project, to build/index.html
2. python3 web/pack.py build
"""
import base64, json, pathlib, shutil, sys

folder = pathlib.Path(sys.argv[1])
pack = folder / "index.pck"
(folder / "game.json").write_text(json.dumps({"pack": base64.b64encode(pack.read_bytes()).decode()}))
pack.unlink()

# The start screen shows before the game data is there, so it needs its own copies.
ui = pathlib.Path(__file__).parent.parent / "ui"
shutil.copy(ui / "art/larkspur.jpg", folder / "cover.jpg")
shutil.copy(ui / "fonts/barlow-condensed-latin-800-italic.woff2", folder / "title.woff2")
shutil.copy(ui / "fonts/barlow-condensed-latin-600-normal.woff2", folder / "words.woff2")

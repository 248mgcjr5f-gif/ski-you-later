"""Turns a Godot web export into files an artifact page can serve.

1. In Godot: Project > Export > Web > Export Project, to build/index.html
2. python3 web/pack.py build
"""
import base64, json, pathlib, sys

folder = pathlib.Path(sys.argv[1])
pack = folder / "index.pck"
(folder / "game.json").write_text(json.dumps({"pack": base64.b64encode(pack.read_bytes()).decode()}))
pack.unlink()

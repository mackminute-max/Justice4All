"""Makes the black and white photograph of every piece of evidence that doesn't have one yet, cut from its scene picture.

python3 tools/more_photos.py /path/to/art/tools

The folder is the Game Art thread's, which holds evidence_photos.py with the filter Mack approved and the large scene pictures."""

import json
import pathlib
import sys

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
from evidence_photos import cut, photo  # noqa: E402

SIZE = (642, 492)


def file_name(item: str) -> str:
    """The same names as own_photo() in ui/case/room_view.gd."""
    if item == "i_ticket":
        return "carbon"
    if item in ("w_ash", "w_tape"):
        return "w-" + item[2:]
    return item[2:]


case = json.loads((ROOT / "data/investigation/starlite.json").read_text(encoding="utf-8"))
for item, info in case["items"].items():
    target = ROOT / "art/photos" / (file_name(item) + ".png")
    if target.exists():
        continue
    x, y, w, h = info["box"]
    scene = case["rooms"][info["area"]][0] + "-scene"
    picture, _ = cut(scene, (x * 100, (x + w) * 100, y * 100, (y + h) * 100))
    photo(picture, sum(item.encode())).convert("L").resize(SIZE, Image.LANCZOS).save(target, optimize=True)
    print(target.name, end=" ")
print()

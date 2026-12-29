"""Validate the playable colony's resource list and data references before export."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def check_resources():
    preset = (ROOT / "export_presets.cfg").read_text()
    listed = set(re.findall(r'"res://([^"]+)"', preset))
    for path in listed:
        require((ROOT / path).is_file(), f"Missing export resource {path}")
    for path in listed:
        if not path.endswith((".tscn", ".gd", ".gdshader")):
            continue
        code = (ROOT / path).read_text()
        for resource in re.findall(r'(?:\b(?:preload|load)\(|\bpath=)"res://([^"]+)"', code):
            require(resource in listed, f"Add {resource} from {path} to export_presets.cfg")
    filters = re.search(r'^include_filter="([^"]+)"', preset, re.MULTILINE)
    require(filters, "Missing export data filters")
    files = {item.strip() for item in filters[1].split(",")}
    for key in ("colony", "civitas"):
        require(f"data/{key}.json" in files, f"Include data/{key}.json in export")


def check_data():
    base = json.loads((ROOT / "data/colony.json").read_text())
    council = json.loads((ROOT / "data/civitas.json").read_text())
    buildings = set(base["buildings"])
    require(buildings.isdisjoint(council["buildings"]), "Conflicting building IDs")
    buildings.update(council["buildings"])
    for kind, *_ in base["sites"]:
        require(kind in buildings, f"Unknown founding site {kind}")
    goods = set(council["prices"]) | {"logs"}
    for key in ("food", "life", "raw"):
        require(set(council[key]) <= goods, f"Unknown item in {key}")
    for kind, recipes in council["recipes"].items():
        require(kind in buildings and recipes, f"Invalid workshop {kind}")
        for order in recipes:
            require(order["good"] in goods and order["count"] > 0, f"Invalid output in {kind}")
            for item, quantity in order["inputs"].items():
                require(item in goods and quantity > 0, f"Invalid {item} input in {kind}")
    for name, options in council["options"].items():
        expected = int if name in {"grace", "camps"} else str
        require(options and all(type(v) is expected for v in options), f"Invalid {name} options")
        require(len(set(options)) == len(options), f"Duplicate {name} option")


if __name__ == "__main__":
    check_resources()
    check_data()
    print("Colony resources and data verified")

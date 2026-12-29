#!/usr/bin/env python3
"""Builds the archived 4X campaign map from open geographic data.

    python3 tools/geography/build_map.py

Writes data/maps/mediterranean.json in the format HexMap.from_dict() reads.
Downloads are kept in tools/geography/.cache. Needs numpy and Pillow.

Sources and licenses are listed in tools/geography/README.md.
"""

import io
import json
import math
import os
import urllib.request
from collections import deque

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, ".cache")
OUTPUT = os.path.join(HERE, "..", "..", "data", "maps", "mediterranean.json")

TILE_URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
NATURAL_EARTH = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/{name}.geojson"
ZOOM = 6

# One hex is 20 km across, flat side to flat side.
HEX_WIDTH_KM = 20.0
SIZE = HEX_WIDTH_KM / math.sqrt(3.0)  # centre to corner
ROW_STEP = 1.5 * SIZE

# The map is a rectangle on a Lambert conformal conic projection, which keeps
# shapes and distances close to true over the whole extent.
EARTH_RADIUS_KM = 6371.0
CENTRAL_MERIDIAN = 30.5
PARALLELS = (28.0, 48.0)
WEST, EAST = -10.5, 71.5  # longitudes of the side edges, measured at 36 N
NORTH, SOUTH = 59.5, 16.5  # latitudes of the top and bottom on the central meridian

# Terrain thresholds, in metres within one hex.
MOUNTAIN_RELIEF = 1250
MOUNTAIN_HEIGHT = 1900
HILL_RELIEF = 450
HIGHLAND_HEIGHT = 1000
HIGHLAND_RELIEF = 180
RIVER_SCALERANK = 6
EXTRA_RIVERS = {"Tevere", "Tiber", "Arno", "Volturno", "Liri", "Garigliano", "Aniene"}

DIRECTIONS = [(1, 0), (1, -1), (0, -1), (-1, 0), (-1, 1), (0, 1)]


# --- projection -----------------------------------------------------------

_p1, _p2 = (math.radians(p) for p in PARALLELS)
_N = math.log(math.cos(_p1) / math.cos(_p2)) / math.log(
    math.tan(math.pi / 4 + _p2 / 2) / math.tan(math.pi / 4 + _p1 / 2))
_F = math.cos(_p1) * math.tan(math.pi / 4 + _p1 / 2) ** _N / _N


def project(lat, lon):
    """Latitude and longitude in degrees to projected km (x east, y north)."""
    lat = np.radians(np.asarray(lat, dtype=float))
    lon = np.radians(np.asarray(lon, dtype=float) - CENTRAL_MERIDIAN)
    rho = EARTH_RADIUS_KM * _F / np.tan(math.pi / 4 + lat / 2) ** _N
    return rho * np.sin(_N * lon), -rho * np.cos(_N * lon)


def unproject(x, y):
    x = np.asarray(x, dtype=float)
    y = np.asarray(y, dtype=float)
    rho = np.hypot(x, y) * np.sign(_N)
    lat = 2 * np.arctan((EARTH_RADIUS_KM * _F / rho) ** (1 / _N)) - math.pi / 2
    lon = np.arctan2(x, -y) / _N
    return np.degrees(lat), np.degrees(lon) + CENTRAL_MERIDIAN


X_MIN = float(project(36.0, WEST)[0])
X_MAX = float(project(36.0, EAST)[0])
Y_MAX = float(project(NORTH, CENTRAL_MERIDIAN)[1])
Y_MIN = float(project(SOUTH, CENTRAL_MERIDIAN)[1])
WIDTH = int((X_MAX - X_MIN) / HEX_WIDTH_KM)
HEIGHT = int((Y_MAX - Y_MIN) / ROW_STEP)


# --- hex grid ---------------------------------------------------------------
# Same layout as src/sim/hex.gd: pointy-top hexes, odd rows half a hex to the
# right, row 0 in the north. Grid coordinates are km east and south of the
# centre of hex (0, 0).

def offset_to_axial(col, row):
    return col - (row - (row & 1)) // 2, row


def axial_to_offset(q, r):
    return q + (r - (r & 1)) // 2, r


def hex_centre(col, row):
    return HEX_WIDTH_KM * (col + 0.5 * (row & 1)), ROW_STEP * row


def hex_at(gx, gy):
    """Axial coordinates of the hex that contains a grid point."""
    q = (math.sqrt(3.0) / 3.0 * gx - gy / 3.0) / SIZE
    r = (2.0 / 3.0 * gy) / SIZE
    s = -q - r
    rq, rr, rs = round(q), round(r), round(s)
    dq, dr, ds = abs(rq - q), abs(rr - r), abs(rs - s)
    if dq > dr and dq > ds:
        rq = -rr - rs
    elif dr > ds:
        rr = -rq - rs
    return int(rq), int(rr)


def grid_to_latlon(gx, gy):
    return unproject(np.asarray(gx) + X_MIN, Y_MAX - np.asarray(gy))


def latlon_to_grid(lat, lon):
    x, y = project(lat, lon)
    return x - X_MIN, Y_MAX - y


def in_map(col, row):
    return 0 <= col < WIDTH and 0 <= row < HEIGHT


def neighbors(col, row):
    q, r = offset_to_axial(col, row)
    return [axial_to_offset(q + dq, r + dr) for dq, dr in DIRECTIONS]


def edge_key(a, b):
    """Matches Hex.edge_key(): a and b are axial coordinates of neighbors."""
    d = DIRECTIONS.index((b[0] - a[0], b[1] - a[1]))
    return [b[0], b[1], d - 3] if d >= 3 else [a[0], a[1], d]


# --- data -------------------------------------------------------------------

def fetch(url, name):
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, name)
    if not os.path.exists(path):
        print("downloading", url)
        with urllib.request.urlopen(url) as response, open(path, "wb") as out:
            out.write(response.read())
    return path


def natural_earth(name):
    with open(fetch(NATURAL_EARTH.format(name=name), name + ".geojson"), encoding="utf-8") as handle:
        return json.load(handle)["features"]


class Elevation:
    """Metres above sea level from Terrarium tiles, fetched as needed."""

    def __init__(self):
        self.tiles = {}

    def tile(self, tx, ty):
        key = (tx, ty)
        if key not in self.tiles:
            path = fetch(TILE_URL.format(z=ZOOM, x=tx, y=ty), "terrarium_%d_%d_%d.png" % (ZOOM, tx, ty))
            rgb = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32)
            self.tiles[key] = rgb[:, :, 0] * 256.0 + rgb[:, :, 1] + rgb[:, :, 2] / 256.0 - 32768.0
        return self.tiles[key]

    def sample(self, lat, lon):
        lat = np.clip(np.asarray(lat, dtype=float), -85.0, 85.0)
        lon = np.asarray(lon, dtype=float)
        scale = 256 * 2 ** ZOOM
        px = (lon + 180.0) / 360.0 * scale
        py = (1.0 - np.log(np.tan(np.radians(lat)) + 1.0 / np.cos(np.radians(lat))) / math.pi) / 2.0 * scale
        px = np.clip(px.astype(int), 0, scale - 1)
        py = np.clip(py.astype(int), 0, scale - 1)
        out = np.zeros(lat.shape, dtype=np.float32)
        tx, ty = px // 256, py // 256
        for key in sorted(set(zip(tx.ravel().tolist(), ty.ravel().tolist()))):
            mask = (tx == key[0]) & (ty == key[1])
            out[mask] = self.tile(*key)[py[mask] % 256, px[mask] % 256]
        return out


def rings_of(geometry):
    if geometry is None:
        return []
    if geometry["type"] == "Polygon":
        return [geometry["coordinates"]]
    if geometry["type"] == "MultiPolygon":
        return geometry["coordinates"]
    return []


def inside(polygon, lon, lat):
    """Even-odd test of points against one polygon (outer ring and holes)."""
    result = np.zeros(lon.shape, dtype=bool)
    for ring in polygon:
        ring = np.asarray(ring, dtype=float)
        x1, y1 = ring[:-1, 0], ring[:-1, 1]
        x2, y2 = ring[1:, 0], ring[1:, 1]
        for i in range(len(x1)):
            if y1[i] == y2[i]:
                continue
            crosses = ((y1[i] > lat) != (y2[i] > lat)) & (
                lon < (x2[i] - x1[i]) * (lat - y1[i]) / (y2[i] - y1[i]) + x1[i])
            result ^= crosses
    return result


def mask_of(features, lat, lon):
    """True for every hex whose centre lies inside one of the features."""
    result = np.zeros(lat.shape, dtype=bool)
    for feature in features:
        for polygon in rings_of(feature["geometry"]):
            outer = np.asarray(polygon[0], dtype=float)
            box = (lon >= outer[:, 0].min()) & (lon <= outer[:, 0].max()) & (
                lat >= outer[:, 1].min()) & (lat <= outer[:, 1].max())
            if box.any():
                found = inside(polygon, lon[box], lat[box])
                result[box] |= found
    return result


def noise(col, row, scale, salt):
    """Smooth value noise from 0 to 1, the same on every run."""
    def corner(cx, cy):
        h = (cx * 374761393 + cy * 668265263 + salt * 1442695041) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0
    x, y = (col + 0.5 * (row & 1)) / scale, row * 0.866 / scale
    x0, y0 = math.floor(x), math.floor(y)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    top = corner(x0, y0) * (1 - fx) + corner(x0 + 1, y0) * fx
    bottom = corner(x0, y0 + 1) * (1 - fx) + corner(x0 + 1, y0 + 1) * fx
    return top * (1 - fy) + bottom * fy


# --- building ---------------------------------------------------------------

def build_terrain():
    cols, rows = np.meshgrid(np.arange(WIDTH), np.arange(HEIGHT))
    cx = HEX_WIDTH_KM * (cols + 0.5 * (rows & 1))
    cy = ROW_STEP * rows
    # 19 sample points a hex: the centre and two rings.
    offsets = [(0.0, 0.0)]
    for ring, count in ((0.45, 6), (0.85, 12)):
        for i in range(count):
            angle = 2 * math.pi * i / count
            offsets.append((ring * SIZE * math.cos(angle), ring * SIZE * math.sin(angle)))
    elevation = Elevation()
    samples = []
    for dx, dy in offsets:
        lat, lon = grid_to_latlon(cx + dx, cy + dy)
        samples.append(elevation.sample(lat, lon))
    samples = np.stack(samples)
    lat, lon = grid_to_latlon(cx, cy)

    below = (samples <= 0.0).sum(axis=0) > len(offsets) // 2
    # Only water joined to the open sea counts; dry land below sea level,
    # such as the Qattara Depression, stays land.
    sea = np.zeros(below.shape, dtype=bool)
    queue = deque()
    for row in range(HEIGHT):
        for col in range(WIDTH):
            if below[row, col] and (row in (0, HEIGHT - 1) or col in (0, WIDTH - 1)):
                sea[row, col] = True
                queue.append((col, row))
    while queue:
        col, row = queue.popleft()
        for ncol, nrow in neighbors(col, row):
            if in_map(ncol, nrow) and below[nrow, ncol] and not sea[nrow, ncol]:
                sea[nrow, ncol] = True
                queue.append((ncol, nrow))
    lakes = [f for f in natural_earth("ne_10m_lakes") if f["properties"].get("scalerank") is not None and f["properties"]["scalerank"] <= 3]
    # The Caspian lies below sea level and is not joined to the ocean.
    lakes += [f for f in natural_earth("ne_10m_geography_marine_polys") if f["properties"].get("name") == "Caspian Sea"]
    water = sea | mask_of(lakes, lat, lon)

    land_samples = np.where(samples > 0.0, samples, 0.0)
    height = land_samples.mean(axis=0)
    relief = land_samples.max(axis=0) - land_samples.min(axis=0)
    deserts = [f for f in natural_earth("ne_10m_geography_regions_polys")
               if f["properties"].get("FEATURECLA") == "Desert"]
    desert = mask_of(deserts, lat, lon)
    # The desert outlines leave out most of Arabia and the Syrian desert.
    # This box adds them; the Levant coast stays green.
    arid = (lat < 33.5) & (lon > 35.5) & (lon < 61.0) & ~((lon < 36.6) & (lat > 31.0))
    desert |= arid

    with open(os.path.join(HERE, "settlements.json"), encoding="utf-8") as handle:
        placed = json.load(handle)
    marsh = set()
    for entry in placed["marshes"]:
        gx, gy = latlon_to_grid(*entry["at"])
        marsh.add(axial_to_offset(*hex_at(float(gx), float(gy))))

    terrain = [["s"] * WIDTH for _ in range(HEIGHT)]
    for row in range(HEIGHT):
        for col in range(WIDTH):
            if water[row, col]:
                continue
            h, r = height[row, col], relief[row, col]
            if r >= MOUNTAIN_RELIEF or h >= MOUNTAIN_HEIGHT:
                code = "m"
            elif r >= HILL_RELIEF or (h >= HIGHLAND_HEIGHT and r >= HIGHLAND_RELIEF):
                code = "h"
            elif (col, row) in marsh:
                code = "w"
            elif desert[row, col]:
                code = "d"
            else:
                # No land cover data is used. Woods are placed by a fixed
                # noise pattern, thick north of the Alps, thin around the
                # Mediterranean and rare south of it, which is a guess at the ancient cover.
                share = 0.5 if lat[row, col] > 45.0 else (0.2 if lat[row, col] > 37.0 else 0.06)
                code = "f" if noise(col, row, 3.0, 7) < share else "p"
            terrain[row][col] = code
    for row in range(HEIGHT):
        for col in range(WIDTH):
            if terrain[row][col] == "s" and any(
                    in_map(c, r) and terrain[r][c] not in "sc" for c, r in neighbors(col, row)):
                terrain[row][col] = "c"
    return terrain, placed


def is_land(terrain, col, row):
    return in_map(col, row) and terrain[row][col] not in "sc"


def build_rivers(terrain):
    """River lines snapped to hex corners, returned as edges between hexes."""
    edges = {}
    step = SIZE * 0.2
    for feature in natural_earth("ne_10m_rivers_lake_centerlines"):
        properties = feature["properties"]
        if properties.get("featurecla") != "River":
            continue
        rank = properties.get("scalerank")
        if (rank is None or rank > RIVER_SCALERANK) and properties.get("name") not in EXTRA_RIVERS:
            continue
        geometry = feature["geometry"]
        if geometry is None:
            continue
        lines = geometry["coordinates"] if geometry["type"] == "MultiLineString" else [geometry["coordinates"]]
        for line in lines:
            line = np.asarray(line, dtype=float)[:, :2]
            gx, gy = latlon_to_grid(line[:, 1], line[:, 0])
            if gx.max() < 0 or gy.max() < 0 or gx.min() > WIDTH * HEX_WIDTH_KM or gy.min() > HEIGHT * ROW_STEP:
                continue
            corners = []
            for i in range(len(gx) - 1):
                length = math.hypot(gx[i + 1] - gx[i], gy[i + 1] - gy[i])
                for t in np.linspace(0.0, 1.0, max(2, int(length / step) + 1)):
                    corner = nearest_corner(gx[i] + (gx[i + 1] - gx[i]) * t, gy[i] + (gy[i + 1] - gy[i]) * t)
                    if not corners or corners[-1] != corner:
                        corners.append(corner)
            for a, b in zip(corners, corners[1:]):
                if math.hypot(a[0] - b[0], a[1] - b[1]) > SIZE * 1.01:
                    continue
                # The two hexes that share the edge from corner a to corner b.
                mx, my = (a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0
                nx, ny = -(b[1] - a[1]), b[0] - a[0]
                norm = math.hypot(nx, ny)
                left = hex_at(mx + nx / norm * SIZE * 0.3, my + ny / norm * SIZE * 0.3)
                right = hex_at(mx - nx / norm * SIZE * 0.3, my - ny / norm * SIZE * 0.3)
                if is_land(terrain, *axial_to_offset(*left)) and is_land(terrain, *axial_to_offset(*right)):
                    edges[tuple(edge_key(left, right))] = True
    return sorted(list(key) for key in edges)


def nearest_corner(gx, gy):
    q, r = hex_at(gx, gy)
    col, row = axial_to_offset(q, r)
    cx, cy = hex_centre(col, row)
    best = None
    for i in range(6):
        angle = math.radians(60.0 * i - 30.0)
        x, y = cx + SIZE * math.cos(angle), cy + SIZE * math.sin(angle)
        distance = (x - gx) ** 2 + (y - gy) ** 2
        if best is None or distance < best[0]:
            best = (distance, (round(x, 3), round(y, 3)))
    return best[1]


def build_regions(terrain, placed):
    taken = {}
    kept = []
    spacing = json.load(open(os.path.join(HERE, "..", "..", "data", "rules.json")))["city_spacing"]
    for entry in placed["settlements"]:
        gx, gy = latlon_to_grid(*entry["at"])
        gx, gy = float(gx), float(gy)
        start = axial_to_offset(*hex_at(gx, gy))
        # The nearest free land hex to the true position.
        options = []
        for row in range(start[1] - 3, start[1] + 4):
            for col in range(start[0] - 3, start[0] + 4):
                if in_map(col, row) and is_land(terrain, col, row) and (col, row) not in taken:
                    cx, cy = hex_centre(col, row)
                    options.append(((cx - gx) ** 2 + (cy - gy) ** 2, col, row))
        # An optional settlement is left out when it has no land on the map
        # or would crowd one placed before it.
        if not options and entry.get("optional"):
            print("left out %s: no land on the map" % entry["id"])
            continue
        _, col, row = min(options)
        q, r = offset_to_axial(col, row)
        crowd = None
        for other in kept:
            oq, orow = offset_to_axial(*other["hex"])
            if max(abs(q - oq), abs(r - orow), abs(q + r - oq - orow)) < spacing:
                crowd = other
                break
        if crowd is not None and entry.get("optional"):
            print("left out %s: too close to %s" % (entry["id"], crowd["id"]))
            continue
        taken[(col, row)] = entry
        entry["hex"] = (col, row)
        entry["point"] = (gx, gy)
        kept.append(entry)
    placed["settlements"] = kept
    placed_list = placed["settlements"]
    for index, a in enumerate(placed_list):
        for b in placed_list[index + 1:]:
            (aq, ar), (bq, br) = offset_to_axial(*a["hex"]), offset_to_axial(*b["hex"])
            apart = max(abs(aq - bq), abs(ar - br), abs(aq + ar - bq - br))
            if apart < spacing:
                raise SystemExit("%s and %s are %d hexes apart; city_spacing is %d" % (a["id"], b["id"], apart, spacing))
    # Each settlement claims the land hexes within reach; a hex goes to the
    # settlement it is closest to, and a settlement always keeps its own hex.
    claims = {}
    for entry in placed["settlements"]:
        frontier = {entry["hex"]}
        seen = {entry["hex"]}
        for _ in range(placed["region_radius"]):
            # Land is claimed outward from the settlement, never through
            # another settlement.
            frontier = {n for h in frontier for n in neighbors(*h)
                        if is_land(terrain, *n) and n not in taken} - seen
            seen |= frontier
        for col, row in seen:
            if (col, row) in taken:
                continue
            cx, cy = hex_centre(col, row)
            distance = ((cx - entry["point"][0]) ** 2 + (cy - entry["point"][1]) ** 2) / entry.get("pull", 1.0) ** 2
            if (col, row) not in claims or distance < claims[(col, row)][0]:
                claims[(col, row)] = (distance, entry["id"])
    for place, entry in taken.items():
        claims[place] = (0.0, entry["id"])
    regions = []
    for entry in placed["settlements"]:
        hexes = [h for h, (_, owner) in claims.items() if owner == entry["id"]]
        regions.append({
            "id": entry["id"],
            "name": entry["name"],
            "owner": entry["owner"],
            "settlement_name": entry["settlement_name"],
            "settlement": list(offset_to_axial(*entry["hex"])),
            "italy": entry.get("italy", True),
            "people": entry["people"],
            "population": entry.get("population", 2),
            "hexes": [list(offset_to_axial(col, row)) for col, row in sorted(hexes, key=lambda h: (h[1], h[0]))],
        })
    return regions


def main():
    print("map is %d by %d hexes" % (WIDTH, HEIGHT))
    terrain, placed = build_terrain()
    rivers = build_rivers(terrain)
    # Desert along a river is a floodplain, as on the Nile and the Euphrates.
    for q, r, direction in rivers:
        for hq, hr in ((q, r), (q + DIRECTIONS[direction][0], r + DIRECTIONS[direction][1])):
            col, row = axial_to_offset(hq, hr)
            if terrain[row][col] == "d":
                terrain[row][col] = "p"
    regions = build_regions(terrain, placed)
    data = {
        "name": "The Roman world",
        "note": "Generated by tools/geography/build_map.py. Do not edit by hand; see tools/geography/README.md.",
        "hex_km": HEX_WIDTH_KM,
        "width": WIDTH,
        "height": HEIGHT,
        "terrain_rows": ["".join(row) for row in terrain],
        "regions": regions,
        "rivers": rivers,
    }
    with open(OUTPUT, "w", encoding="utf-8") as handle:
        handle.write("{\n")
        keys = list(data)
        for key in keys:
            value = data[key]
            if key == "terrain_rows":
                body = "[\n" + ",\n".join('\t\t"%s"' % row for row in value) + "\n\t]"
            elif key == "regions":
                body = "[\n" + ",\n".join("\t\t" + json.dumps(region) for region in value) + "\n\t]"
            else:
                body = json.dumps(value)
            handle.write('\t"%s": %s%s\n' % (key, body, "," if key != keys[-1] else ""))
        handle.write("}\n")
    print("wrote %s: %d river edges, %d regions" % (os.path.relpath(OUTPUT), len(rivers), len(regions)))


if __name__ == "__main__":
    main()

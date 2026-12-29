# Archived 4X map builder

The colony uses its own coastal map. This tool only affects the older campaign.

Builds `data/maps/mediterranean.json`, the campaign map, from open geographic
data. The game does not need this tool to run. Use it only to change the map.

```sh
pip install numpy Pillow
python3 tools/geography/build_map.py
```

The first run downloads about 30 MB into `tools/geography/.cache/`, which git
ignores. The result is the same on every run with the same settings.

## What to edit

- `settlements.json`: towns with their latitude and longitude, the faction
  and people of each, the size of its city, and hand-placed marshes. An
  entry marked `optional` is left out when it would crowd an earlier one.
  A new owner also needs an entry in `data/factions.json`.
- The constants at the top of `build_map.py`: map edges, hex size, and the
  height thresholds for hills and mountains.

How the terrain is decided is described in `docs/design.md`, "How the map is
made".

## Sources and licenses

- **Natural Earth** 1:10m rivers, lakes, marine areas and geographic regions,
  version 5.1.2, from <https://github.com/nvkelso/natural-earth-vector>.
  Public domain.
- **Terrain Tiles** on AWS Open Data (Mapzen "terrarium" elevation tiles),
  <https://registry.opendata.aws/terrain-tiles/>. Free to use with
  attribution. The tiles combine several open sources; for this extent they
  are mainly SRTM (NASA/USGS, public domain), GMTED2010 (USGS, public domain),
  ETOPO1 (NOAA, public domain) and EU-DEM (produced using Copernicus data and
  information funded by the European Union). Full attribution list:
  <https://github.com/tilezen/joerd/blob/master/docs/attribution.md>.
- Settlement positions are entered by hand from general historical knowledge.

Nothing here comes from Civilization VI, Total War: Rome II or Divide et
Impera.

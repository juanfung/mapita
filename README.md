# mapita

A bilingual (English/Spanish) Shiny app mapping local playgrounds and coffee shops.

## Pulling OpenStreetMap data

`scripts/pull_osm.py` downloads every playground and café in a region from OpenStreetMap and saves them to `data/osm/<region>.json`. Python is managed with [uv](https://docs.astral.sh/uv/). From the repo folder:

```
uv run scripts/pull_osm.py montgomery
```

The first run sets up the environment from `pyproject.toml` and `uv.lock`.

It sends one query to the public Overpass API, so run it now and then, not on a schedule. The data is © OpenStreetMap contributors under the ODbL; the output file carries that credit.

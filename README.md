# mapita

A bilingual (English/Spanish) Shiny app mapping local playgrounds and coffee shops.

## Pulling OpenStreetMap data

`scripts/pull_osm.py` downloads every playground and café in a region from OpenStreetMap and saves them to `data/osm/<region>.json`. It needs Python 3 and the `requests` package.

```
pip install requests
python scripts/pull_osm.py montgomery
```

It sends one query to the public Overpass API, so run it now and then, not on a schedule. The data is © OpenStreetMap contributors under the ODbL; the output file carries that credit.

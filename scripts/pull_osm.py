"""Pull playgrounds and cafés for one region from OpenStreetMap.

Usage (from the repo folder):
    uv run scripts/pull_osm.py montgomery

This sends one query to the public Overpass API, keeps a few fields for
each place, and writes data/osm/<region>.json. Run it now and then by
hand, not from the website. uv installs the requests package it needs
(see pyproject.toml).

OSM data is under the Open Database License (ODbL). The output file
carries the credit and the date it was pulled, so keep it with the data.
"""

import json
import sys
from datetime import date
from pathlib import Path

import requests

OVERPASS_URL = "https://overpass-api.de/api/interpreter"

# Overpass asks every client to say who it is.
USER_AGENT = "mapita/0.1 (hobby map of playgrounds and cafes)"

# How long the Overpass server may work on the query, in seconds.
QUERY_TIMEOUT = 90

# Regions, as boxes: (south, west, north, east) in degrees.
# "montgomery" covers only Gaithersburg, Germantown and Rockville for now.
# The edges are rough; widen the box as the map grows.
REGIONS = {
    "montgomery": (39.03, -77.33, 39.22, -77.08),
}

# OSM tags we keep when a place has them. Everything else is dropped.
EXTRA_TAGS = ["opening_hours", "outdoor_seating", "wheelchair", "website"]

ATTRIBUTION = "© OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright"


def build_query(box):
    """Return the Overpass query for playgrounds and cafés inside the box."""
    south, west, north, east = box
    bbox = f"{south},{west},{north},{east}"
    # nwr = nodes, ways and relations, so we get points and areas.
    # "out center" gives each area one center point we can use as its location.
    return f"""
[out:json][timeout:{QUERY_TIMEOUT}];
(
  nwr["leisure"="playground"]({bbox});
  nwr["amenity"="cafe"]({bbox});
);
out center tags;
"""


def to_place(element):
    """Turn one Overpass element into the small dict we keep."""
    tags = element.get("tags", {})

    # Nodes have lat/lon directly; ways and relations have a center.
    if "lat" in element:
        lat, lng = element["lat"], element["lon"]
    else:
        lat, lng = element["center"]["lat"], element["center"]["lon"]

    place = {
        "osm_id": f"{element['type']}/{element['id']}",
        "type": "playground" if tags.get("leisure") == "playground" else "cafe",
        "name": tags.get("name"),
        "lat": round(lat, 6),
        "lng": round(lng, 6),
    }
    for tag in EXTRA_TAGS:
        if tag in tags:
            place[tag] = tags[tag]
    return place


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in REGIONS:
        print("Usage: uv run scripts/pull_osm.py <region>")
        print("Regions:", ", ".join(REGIONS))
        sys.exit(1)
    region = sys.argv[1]

    print(f"Asking Overpass for playgrounds and cafés in {region}...")
    response = requests.post(
        OVERPASS_URL,
        data={"data": build_query(REGIONS[region])},
        headers={"User-Agent": USER_AGENT},
        timeout=QUERY_TIMEOUT + 30,  # a little longer than the server's own limit
    )
    response.raise_for_status()
    elements = response.json()["elements"]

    places = [to_place(e) for e in elements]
    # Sort so the file changes as little as possible between runs.
    places.sort(key=lambda p: (p["type"], p["name"] or "", p["osm_id"]))

    output = {
        "region": region,
        "pulled": date.today().isoformat(),
        "attribution": ATTRIBUTION,
        "places": places,
    }
    # Save next to the repo's other data, wherever the script is run from.
    repo_root = Path(__file__).resolve().parent.parent
    out_path = repo_root / "data" / "osm" / f"{region}.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(output, indent=2, ensure_ascii=False) + "\n")

    playgrounds = sum(p["type"] == "playground" for p in places)
    cafes = len(places) - playgrounds
    unnamed = sum(p["name"] is None for p in places)
    print(f"Wrote {out_path.relative_to(repo_root)}: {playgrounds} playgrounds, {cafes} cafés ({unnamed} without a name).")


if __name__ == "__main__":
    main()

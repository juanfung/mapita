# mapita plan

This is the plan for rebuilding mapita before any new code gets written. It collects the decisions made in November 2026 so the work has one place to point to. Nothing here is final; change it as things get tried.

## What mapita is for

Parents spend a lot of time at playgrounds, and a lot of them want good coffee. mapita is a map of playgrounds and coffee shops with personal notes: scores, a short review and photos from actual visits. It answers two questions:

- I like this café. Is there a decent playground close by?
- We're at this playground. Where's the nearest good coffee?

The thing that sets it apart from Google Maps is the **pair**: a playground and a café that work well together, close enough to walk or a short drive apart.

Who it's for, in order:

1. Me, as a planner for where to go next.
2. Friends and family, to test it.
3. Eventually the public. It's a free project with no plans to charge.

## Where it starts

Gaithersburg, Germantown and Rockville first. The data is set up so that adding the rest of Montgomery County, and later other counties, means running the same scripts on a new area. The app itself shouldn't need changes to grow.

## Stack

- **Site:** plain JavaScript and Leaflet 1.9.x, no framework and no build step to start. Leaflet 2.0 is still in beta (beta 6 as of Dec 2026) and changes a lot, so stay on 1.9 until 2.0 is released and settled.
- **Hosting:** GitHub Pages. It's free, serves over HTTPS (browsers only allow "near me" location on secure pages), and its limits are 1 GB per site and a soft 100 GB of traffic a month. Pages on a free account needs the repo to be public, which it already is.
- **Helper scripts:** Python, run on my computer. They pull data, export the Sheet and prepare photos. [uv](https://docs.astral.sh/uv/) manages Python and the packages: they're listed in `pyproject.toml` and pinned in `uv.lock`, and every script runs with `uv run`, never bare `python` or `pip`.
- **No server, no logins, no database.** Only I write reviews, so a static site is enough.

## How data moves

```
OpenStreetMap ── pull_osm.py ──> data/osm/<region>.json   (public places, ODbL)

Google Form (visit log) ──> Google Sheet ──> export_sheet.py ──> data/<region>.json   (my places)
                                 ↑
          Google Photos "mapita" album ── download ── prep_photos.py ──> photos/*.webp

data/*.json + photos/ ──> GitHub Pages site
```

- The **Google Sheet** is the master copy of my places. I edit it, including from my phone.
- The site never reads the Sheet live. A script exports it to JSON in the repo. That keeps the site working if Google is down, keeps a history of every change, and avoids publishing the Sheet itself.
- **OpenStreetMap data stays in its own files**, apart from my reviews and scores. That keeps its license simple to follow (see below).
- One file per region, starting with `montgomery`.

## Data sources and licensing

**OpenStreetMap is the main source** for playgrounds and cafés. It has one license everywhere, the Open Database License (ODbL): credit OpenStreetMap on the map, and share any database built from OSM under the same terms. Keeping OSM-derived data in its own files makes that easy. Before going public, reread the OSM attribution guidelines and check how the ODbL treats my own places that started from an OSM match.

The pull script should be polite to the public Overpass server: run it now and then (not from the website, never on every page load), save the result in the repo, and send a User-Agent that names mapita.

**Government park data is only for spotting gaps, never copied into the app.** Montgomery Parks lists around 265 playgrounds county-wide (January 2026), but Rockville and Gaithersburg run their own parks, so no single government list covers the whole area. None of these sources clearly allows copying into a public map. The next section says where each one's terms are and what to look for.

If OSM is missing a playground, I can add it to OSM myself from my own visit. Copying it in from a city dataset isn't allowed.

**My own data is mine:** reviews, scores, photos and the coordinates from my phone.

**Map tiles:** the prototype uses CARTO's Positron tiles. Check the tile provider's terms before the site goes public.

## Checking park data licenses

Government park lists are useful for spotting playgrounds that OSM is missing. Before using one for anything more than a look, check what its terms allow. Checked Dec 29, 2026; anything marked unconfirmed still needs a look in a browser.

**What to look for on each page**

1. **A named license**, like CC0, public domain or CC BY. A line like "provided as is" is only a disclaimer. It says nothing about reuse.
2. **Whether it can be shown in someone else's map or app.** Look for words like redistribute, display, share or derivative works.
3. **What credit it asks for**, including any disclaimer text that has to appear on the site.
4. **Whether it can go into OSM.** Only public domain or CC0-style data can be added to OSM freely. CC BY 4.0 needs a signed waiver, and anything that bans commercial use or changes is out ([OSM's ODbL compatibility page](https://wiki.openstreetmap.org/wiki/Import/ODbL_Compatibility)). Custom city terms usually mean asking.
5. **Whether the permission can be taken back.** A "revocable" license can be withdrawn.

**Where each source's terms are**

- **Montgomery Parks (M-NCPPC):** playgrounds are a category in the [Asset Points service](https://services1.arcgis.com/HbzrdBZjOwNHp70P/ArcGIS/rest/services/Assets_Pt/FeatureServer). Its metadata gives a credit line ("Montgomery Parks Data Analytics Section...") and says the data is "AS IS," but names no license. The service page lists a contact at that section, which is who to ask.
- **Montgomery Planning (also M-NCPPC):** the [Parks dataset](https://data-mcplanning.hub.arcgis.com/datasets/e9a1b98043c441d6a941c775264edd72) on the Planning hub. Search results in November quoted a license allowing reuse with credit. Unconfirmed: the license text didn't load when I opened the page, so check its License section in a browser.
- **Montgomery County government (dataMontgomery):** [terms of use](https://data.montgomerycountymd.gov/terms-of-use), no named license. Sites that use the data have to show the county's disclaimer text, can't suggest the county endorses them, and have to stop if the county asks. Parks are run by Montgomery Parks, not the county government, so this may not be where playground data lives.
- **Rockville:** the city's [Maps and Open Data page](https://www.rockvillemd.gov/services/maps-and-open-data/) says its data is for public use and sharing, "as is." The [Rockville parks dataset](https://data-rockvillemd.opendata.arcgis.com/datasets/99a0754eb6ee4cbeb5a0f0bee54f154a_3) has its own license text, of which I could only read the start. November notes said it allows sharing with credit. Unconfirmed: read the full text on the dataset page. It lists parks, not which ones have playgrounds.
- **Gaithersburg:** the [City GIS Data Terms of Use](https://maps.gaithersburgmd.gov/pdf/GaithersburgGISDataAgreement.pdf) say the city owns the data and gives a limited, revocable license, keeping all rights it doesn't spell out. Nothing grants display on a public map. Treat it as ask first.

**So far:** none of these is clearly fine to copy into a public map or into OSM. Looking at them to find gaps in OSM, then adding a playground to OSM from my own visit, is fine. If one source would really help, email the agency and ask, describing mapita as a free, non-commercial map.

## Scoring

Three scores, all mine:

| Score | Applies to | Scale |
|---|---|---|
| Kid enjoyment | playgrounds | 1 to 5 |
| Parent recharge | cafés | 1 to 5 |
| Worth the drive | both | yes / no |

No generic star rating. These say more.

## Pairs

A pair is one playground and one café within one of two distances:

- **Walkable:** about 800 m, roughly a 10 minute walk.
- **Quick drive:** up to 5 km for now. Revisit once there are real places to try it on.

Both start as straight-line distances, worked out with the haversine formula. (The prototype measured in web map units, which stretches distances by about 29% at our latitude, so its 500 m search was really about 390 m.) Real walking or driving times can come later if straight lines feel wrong.

"Near me" centers the map on my location and lists the nearest pairs, sorted by distance. Tapping a pair shows both places with photos and reviews.

## The Google Sheet

One Sheet with two tabs.

**`places`**: one row per place. The export script reads only this tab.

| Column | What goes in it |
|---|---|
| `id` | short stable id, like `pg-001` or `cafe-001` |
| `type` | `playground` or `cafe` |
| `name` | place name |
| `lat`, `lng` | coordinates |
| `address` | street address |
| `area` | Gaithersburg, Germantown, Rockville, ... |
| `region` | which data file it goes in, e.g. `montgomery` |
| `status` | `visited` or `want to try` |
| `kid_enjoyment` | 1 to 5, playgrounds only |
| `parent_recharge` | 1 to 5, cafés only |
| `worth_the_drive` | yes / no |
| `review_en` | a sentence or two, in English |
| `review_es` | Spanish version, drafted by Claude |
| `review_es_status` | `draft` until I've read it, then `checked` |
| `tags` | separated by `;` (list below) |
| `photos` | photo file names, separated by `;` |
| `last_visited` | month only, `YYYY-MM` |
| `osm_id` | OSM id, if it matches an OSM place |
| `maps_url` | link to the place on a map |

Tags for playgrounds: shade, restrooms, fenced, toddler area, splash pad.
Tags for cafés: outdoor seating, changing table, kid-friendly, stroller room.

**`visits`**: filled by the Google Form, one row per visit. I copy what matters into `places` by hand. With fewer than ten places so far, that's quicker than automating it.

## The visit form

A Google Form on my phone, for logging a visit while I'm still there:

1. Place name (pick from a list, or type a new one)
2. Type: playground or café
3. Visit date
4. Kid enjoyment, 1 to 5 (playgrounds)
5. Parent recharge, 1 to 5 (cafés)
6. Worth the drive? yes / no
7. A sentence or two about it
8. Tags (checkboxes, same lists as the Sheet)
9. Map link, for a new place
10. Photos (optional upload)

Form photo uploads go to my Google Drive and need me signed in to Google, which is fine since only I use the form.

## Spanish

- Fully bilingual. I write reviews in English; Claude drafts `review_es` and marks it `draft`. I read it and change it to `checked`.
- Until a review is checked, the Spanish version of the site shows the English review.
- Button and menu text lives in one small translation file.
- The site opens in English or Spanish to match the phone's language, with a toggle to switch.

## Photos

1. Put the photos I want to use in a Google Photos album called "mapita."
2. Download the album to my computer.
3. Run `prep_photos.py`: resize to about 1600 px, save as WebP, and strip all metadata, including GPS location, before anything is published.
4. Only the shrunk copies go in the repo. Originals stay in Google Photos.

Keep kids' faces out of published photos. At about 200 KB each, even 500 photos come to around 100 MB, well within GitHub's limits.

Matching photos to places by their GPS data was an idea for later. With so few places, doing it by hand is faster.

## The OSM layer as a to-visit planner

With only a handful of reviewed places, the map is most useful early on as my own planner: "playgrounds I haven't been to, a quick drive from a café I like." So the OSM layer comes in Phase 1, but only for me, behind a setting that's off by default. It stays off for friends and family until it's ready. (Since the site is public, this hides the layer rather than keeping it secret. That's fine, because OSM data is public anyway.)

## What happens to the Shiny app

`app.R` stays where it is for now as the reference prototype. Ideas worth keeping from it: the three ways to search, bilingual popups, and the two scores.

Once the JavaScript version does what the prototype does, move `app.R` and `setup.R` into a `prototype-shiny/` folder with a short note, rather than deleting them. Known issues in the prototype that the rebuild fixes, not the old code: the icons were never committed, distances are off by about 29%, switching language clears search results, and "All" mode can list the same café more than once.

## Roadmap

**Phase 0: setup and data**

- [x] Write this plan
- [ ] Get set up on my computer, and check for the old icons there
- [ ] Make the Sheet (both tabs) and the visit form
- [x] `scripts/pull_osm.py`, which pulls every playground and café in the starting area from OSM (details below)
- [ ] **Next up:** run it once to see how well OSM covers the area
- [ ] `scripts/export_sheet.py`
- [ ] `scripts/prep_photos.py`
- [ ] Log visits to get past ten places

**Phase 1: friends and family version**

- JavaScript and Leaflet site on GitHub Pages
- My places with photos, scores and reviews
- "Near me" and the list of pairs
- English and Spanish
- OSM to-visit layer, for me only

**Phase 2: polish**

- Filter by tag
- Show "want to try" places
- Shareable links to a place
- Install to the phone's home screen (PWA)
- Marker clustering once there are a few thousand markers
- Real walking and driving times, if straight lines feel wrong

**Phase 3: public**

- OSM layer for everyone
- A Google Form for suggested places, which I approve
- Custom domain
- Recheck tile terms and OSM attribution
- Add the rest of Montgomery County, then other counties

## The OSM pull script

`scripts/pull_osm.py` is written but hasn't been run yet. Run it with `uv run scripts/pull_osm.py montgomery`. It:

- Queries the Overpass API for `leisure=playground` and `amenity=cafe` inside a box covering Gaithersburg, Germantown and Rockville. It includes points and areas, using the center of an area as its location.
- Keeps a short list of fields: `osm_id`, `type`, `name`, `lat`, `lng`, and a few useful tags if present (opening hours, outdoor seating, wheelchair access, website).
- Writes `data/osm/montgomery.json`, with the OSM credit and the date pulled in the file.
- Uses only Python's standard library plus `requests`, set up by uv.
- Takes the region as an argument, so the same script works for the next area.

A first run will also show how well OSM covers the area, which is worth knowing before anything else.

## Open questions

- Export the Sheet by downloading a CSV, or have the script read it through Google's API? Starting with a downloaded CSV is simplest.
- Ask Gaithersburg about its data, or rely on OSM alone?

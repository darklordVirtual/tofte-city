#!/usr/bin/env python3
"""Fetch the official Norwegian road sign faces the Tofte signs need.

Source: Wikimedia Commons, the "NO road sign <number>.svg" set, drawn after
Statens vegvesen's sign standard. Each file's licence is read from Commons and
only public domain, CC0 and CC BY files are taken. PNG renders (256 px wide) go
to data/cache/signs/ (not committed); tools/pack_signs.gd then packs them into
assets/signs/atlas.png with assets/signs/atlas.json, which lists every face with
its source page and licence. Both files get a row in assets/MANIFEST.csv.

Signs whose face is text (street names, direction signs, sub-signs) are not
fetched: the game writes their real text from NVDB.

Run: python3 tools/fetch_signs.py
"""
import csv
import datetime
import hashlib
import json
import os
import subprocess
import time
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "data", "cache", "signs")
OUT_DIR = os.path.join(ROOT, "assets", "signs")
MANIFEST = os.path.join(ROOT, "assets", "MANIFEST.csv")
NVDB = os.path.join(ROOT, "data", "nvdb.json")
UA = {"User-Agent": "asset-fetch/1.0 (road sign textures for a hobby project)"}
API = "https://commons.wikimedia.org/w/api.php?"
# NVDB number -> Commons file number, where they differ
ALIAS = {"516": "516.H"}
# faces the game draws itself from the sign's text
TEXT_SIGNS = ("713", "723", "727", "729", "804", "808")
# always fetched: used by generated details (bus stop sign at the shelter)
EXTRA = ("512",)
OK_LICENCES = ("pd", "cc0", "cc-by")


def api(params):
    req = urllib.request.Request(API + urllib.parse.urlencode(params), headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def main():
    os.makedirs(CACHE, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    signs = json.load(open(NVDB, encoding="utf8"))["signs"]
    wanted = sorted(set(s["no"] for s in signs) | set(EXTRA))
    wanted = [n for n in wanted if n.split(".")[0] not in TEXT_SIGNS]
    titles = {"File:NO road sign %s.svg" % ALIAS.get(n, n): n for n in wanted}
    r = api({"action": "query", "titles": "|".join(sorted(titles)), "prop": "imageinfo",
             "iiprop": "url|extmetadata", "iiurlwidth": 256, "format": "json"})
    index = {}
    for page in r["query"]["pages"].values():
        no = titles.get(page["title"])
        if no is None or "imageinfo" not in page:
            continue
        ii = page["imageinfo"][0]
        meta = ii["extmetadata"]
        lic = (meta.get("License", {}).get("value") or "").lower()
        if not lic.startswith(OK_LICENCES) or lic.startswith("cc-by-sa") or lic.startswith("cc-by-n"):
            print("skipped (licence %s): %s" % (lic, page["title"]))
            continue
        path = os.path.join(CACHE, no + ".png")
        if not os.path.exists(path):
            req = urllib.request.Request(ii["thumburl"], headers=UA)
            with urllib.request.urlopen(req, timeout=60) as resp:
                open(path, "wb").write(resp.read())
            time.sleep(1.0)
        index[no] = {"source": ii["descriptionurl"],
                     "licence": meta.get("LicenseShortName", {}).get("value", lic)}
    missing = [n for n in wanted if n not in index]
    json.dump(index, open(os.path.join(CACHE, "index.json"), "w", encoding="utf8"), indent=1, sort_keys=True)
    subprocess.run(["godot", "--headless", "--path", ROOT, "-s", "tools/pack_signs.gd"], check=True,
                   stdout=subprocess.DEVNULL)
    today = datetime.date.today().isoformat()
    rows = list(csv.reader(open(MANIFEST, newline="", encoding="utf8")))
    rows = [x for x in rows if x and x[0] not in ("assets/signs/atlas.png", "assets/signs/atlas.json")]
    for f in ("atlas.png", "atlas.json"):
        sha = hashlib.sha256(open(os.path.join(OUT_DIR, f), "rb").read()).hexdigest()
        rows.append(["assets/signs/" + f,
                     "https://commons.wikimedia.org/wiki/Category:SVG_road_signs_in_Norway (per face: assets/signs/atlas.json)",
                     "Wikimedia Commons contributors after Statens vegvesen",
                     "CC0 or public domain (official Norwegian road signs; each face listed in atlas.json)", sha, today])
    with open(MANIFEST, "w", newline="", encoding="utf8") as f:
        csv.writer(f, lineterminator="\n").writerows(rows)
    print("%d faces packed, no official file found for: %s" % (len(index), ", ".join(missing) or "none"))


if __name__ == "__main__":
    main()

"""Download the CC0 PBR textures the game uses from ambientCG and record them
in assets/MANIFEST.csv (SDD 5.1, R-LEGAL-01).

ambientCG licence, read 2026-12-27 at https://docs.ambientcg.com/license/ :
"All ambientCG assets are provided under the Creative Commons CC0 1.0 Universal License."

Only the colour, normal (OpenGL), roughness and ambient occlusion maps at 1K are
kept. Standard library only.  Usage: python3 tools/fetch_assets.py
"""
import csv
import datetime
import hashlib
import io
import os
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "assets", "textures")
MANIFEST = os.path.join(ROOT, "assets", "MANIFEST.csv")
AUTHOR = "ambientCG (Lennart Demes)"
LICENCE = "CC0 1.0"
KEEP = ("Color", "NormalGL", "Roughness", "AmbientOcclusion", "Opacity")
# id -> what it is used for
ASSETS = {
    "Planks010": "painted timber cladding",
    "RoofingTiles012A": "orange-red clay roof tiles",
    "RoofingTiles013A": "dark roof tiles",
    "Bricks020": "red brick (school)",
    "Asphalt026B": "road asphalt",
    "Gravel022": "gravel roads, paths, flat roofs",
    "Grass004": "lawn and meadow",
    "Ground024": "forest floor",
    "Ground055S": "beach sand",
    "Rock020": "sea-worn rock",
    "Plaster001": "rendered walls (shops, flats)",
    "Concrete034": "foundations, steps, kerbs",
    "CorrugatedSteel005": "industrial cladding",
    "Moss002": "clipped garden hedges (stand-in for a hedge scan)",
    "Asphalt031": "pavements: worn light asphalt",
    "Granite005A": "granite kerb stones",
    "Fence003": "chain-link fences (with opacity map)",
    "ManholeCover009": "cast-iron manhole covers (decal with opacity)",
    "Rock030": "natural stone retaining walls",
}


def main():
    os.makedirs(DEST, exist_ok=True)
    rows = []
    today = datetime.date.today().isoformat()
    for aid in ASSETS:
        url = "https://ambientcg.com/get?file=%s_1K-JPG.zip" % aid
        out_dir = os.path.join(DEST, aid)
        have = os.path.isdir(out_dir) and any(f.endswith("Color.jpg") for f in os.listdir(out_dir))
        if not have:
            req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
            with urllib.request.urlopen(req, timeout=120) as r:
                body = r.read()
            os.makedirs(out_dir, exist_ok=True)
            with zipfile.ZipFile(io.BytesIO(body)) as z:
                for name in z.namelist():
                    kind = name.rsplit("_", 1)[-1].split(".")[0]
                    if kind in KEEP and name.lower().endswith(".jpg"):
                        with open(os.path.join(out_dir, "%s.jpg" % kind), "wb") as f:
                            f.write(z.read(name))
            print("fetched", aid, len(body))
        for f in sorted(os.listdir(out_dir)):
            if not f.endswith(".jpg"):
                continue
            p = os.path.join(out_dir, f)
            sha = hashlib.sha256(open(p, "rb").read()).hexdigest()
            rows.append(["assets/textures/%s/%s" % (aid, f), "https://ambientcg.com/a/" + aid,
                         AUTHOR, LICENCE, sha, today])
    # Rows for other asset kinds (written by other tools) are kept as they are.
    other = []
    if os.path.exists(MANIFEST):
        with open(MANIFEST, newline="", encoding="utf8") as f:
            other = [r for r in list(csv.reader(f))[1:] if r and not r[0].startswith("assets/textures/")]
    with open(MANIFEST, "w", newline="", encoding="utf8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["path", "source_url", "author", "licence", "sha256", "date"])
        w.writerows(rows + other)
    print(len(rows), "files in manifest")


if __name__ == "__main__":
    main()

"""Download the CC0 Poly Haven tree scans the impostors are baked from.

Poly Haven licence, https://polyhaven.com/license : all assets are CC0.
The source models are large and stay in data/cache/trees/ (git-ignored). Only
the baked impostor textures (tools/bake_tree_impostors.py) go into assets/.

Run it again after baking: it then records the baked files in
assets/MANIFEST.csv (R-LEGAL-01).

Standard library only.  Usage: python3 tools/fetch_trees.py
"""
import csv
import datetime
import hashlib
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "data", "cache", "trees")
UA = {"User-Agent": "asset-fetch/1.0"}
LIMIT = 200 * 1000 * 1000  # owner rule: ask before any single download over 200 MB
# id -> texture resolution of the glTF package
TREES = {
    "pine_sapling_small": "2k",
    "fir_sapling_medium": "1k",
    "island_tree_02": "1k",
    "tree_small_02": "1k",
}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=600) as r:
        return r.read()


def manifest():
    """Replaces the assets/trees/ rows with what is on disk."""
    path = os.path.join(ROOT, "assets", "MANIFEST.csv")
    with open(path, newline="", encoding="utf8") as f:
        rows = [r for r in list(csv.reader(f))[1:] if r and not r[0].startswith("assets/trees/")]
    today = datetime.date.today().isoformat()
    for tid in sorted(TREES):
        d = os.path.join(ROOT, "assets", "trees", tid)
        if not os.path.isdir(d):
            continue
        authors = json.loads(get("https://api.polyhaven.com/info/" + tid))["authors"]
        for name in sorted(os.listdir(d)):
            if name.endswith(".import"):
                continue
            sha = hashlib.sha256(open(os.path.join(d, name), "rb").read()).hexdigest()
            rows.append(["assets/trees/%s/%s" % (tid, name), "https://polyhaven.com/a/" + tid,
                         "Poly Haven (%s); baked to impostor" % " & ".join(authors), "CC0 1.0", sha, today])
    with open(path, "w", newline="", encoding="utf8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["path", "source_url", "author", "licence", "sha256", "date"])
        w.writerows(rows)


def main():
    for tid, res in TREES.items():
        info = json.loads(get("https://api.polyhaven.com/files/" + tid))
        g = info["gltf"][res]["gltf"]
        files = {os.path.basename(g["url"]): g}
        files.update(g.get("include", {}))
        total = sum(f["size"] for f in files.values())
        if total > LIMIT:
            raise SystemExit("%s is %d MB, over the 200 MB limit" % (tid, total // 1000000))
        for rel, f in files.items():
            out = os.path.join(DEST, tid, rel)
            if os.path.isfile(out) and os.path.getsize(out) == f["size"]:
                continue
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with open(out, "wb") as fh:
                fh.write(get(f["url"]))
        print(tid, res, "%.0f MB" % (total / 1e6))
    manifest()


if __name__ == "__main__":
    main()

"""Download the CC0 Poly Haven tree scans the impostors are baked from.

Poly Haven licence, https://polyhaven.com/license : all assets are CC0.
The source models are large and stay in data/cache/trees/ (git-ignored). Only
the baked impostor textures (tools/bake_tree_impostors.py) go into assets/.

Run it again after baking: it then records the baked files in
assets/MANIFEST.csv (R-LEGAL-01).

Standard library only.  Usage: python3 tools/fetch_trees.py [id ...]
(with ids: fetch only those and leave the manifest alone)
"""
import csv
import datetime
import hashlib
import json
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "data", "cache", "trees")
UA = {"User-Agent": "asset-fetch/1.0"}
# The owner lifted the 200 MB ask for these free CC0 scans on 2026-12-27
# ("use everything possible", docs/decisions.md). Still refuse anything absurd.
LIMIT = 1000 * 1000 * 1000
# id -> (package format, texture resolution). The mature pine and fir come as
# .blend: the smallest packages (627 MB and 275 MB).
TREES = {
    "pine_tree_01": ("blend", "1k"),
    "fir_tree_01": ("blend", "1k"),
    "island_tree_02": ("gltf", "1k"),
    "tree_small_02": ("gltf", "1k"),
    "shrub_02": ("gltf", "2k"),
    "shrub_04": ("gltf", "2k"),
}
# baked outputs live in assets/trees/<id>/ for these ids
BAKED = sorted(set(TREES) - {"shrub_02", "shrub_04"} | {"bush_01"})


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=600) as r:
        return r.read()


def manifest():
    """Replaces the assets/trees/ rows with what is on disk."""
    path = os.path.join(ROOT, "assets", "MANIFEST.csv")
    with open(path, newline="", encoding="utf8") as f:
        rows = [r for r in list(csv.reader(f))[1:] if r and not r[0].startswith("assets/trees/")]
    today = datetime.date.today().isoformat()
    for tid in BAKED:
        d = os.path.join(ROOT, "assets", "trees", tid)
        if not os.path.isdir(d):
            continue
        src = json.load(open(os.path.join(d, "impostor.json"), encoding="utf8"))["source"]
        authors = json.loads(get("https://api.polyhaven.com/info/" + src.rsplit("/", 1)[1]))["authors"]
        for name in sorted(os.listdir(d)):
            if name.endswith(".import"):
                continue
            sha = hashlib.sha256(open(os.path.join(d, name), "rb").read()).hexdigest()
            how = "simplified mesh" if name.endswith(".glb") else "baked to impostor"
            rows.append(["assets/trees/%s/%s" % (tid, name), src,
                         "Poly Haven (%s); %s" % (" & ".join(authors), how), "CC0 1.0", sha, today])
    with open(path, "w", newline="", encoding="utf8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["path", "source_url", "author", "licence", "sha256", "date"])
        w.writerows(rows)


def main():
    only = sys.argv[1:]
    for tid, (fmt, res) in TREES.items():
        if only and tid not in only:
            continue
        info = json.loads(get("https://api.polyhaven.com/files/" + tid))
        g = info[fmt][res][fmt]
        files = {os.path.basename(g["url"]): g}
        files.update(g.get("include", {}))
        total = sum(f["size"] for f in files.values())
        if total > LIMIT:
            raise SystemExit("%s is %d MB, over the limit" % (tid, total // 1000000))
        for rel, f in files.items():
            out = os.path.join(DEST, tid, rel)
            if os.path.isfile(out) and os.path.getsize(out) == f["size"]:
                continue
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with urllib.request.urlopen(urllib.request.Request(f["url"], headers=UA), timeout=600) as r, \
                    open(out + ".part", "wb") as fh:
                while True:
                    chunk = r.read(1 << 20)
                    if not chunk:
                        break
                    fh.write(chunk)
            os.replace(out + ".part", out)
        print(tid, fmt, res, "%.0f MB" % (total / 1e6), flush=True)
    if not only:
        manifest()


if __name__ == "__main__":
    main()

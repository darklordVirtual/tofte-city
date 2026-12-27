"""Rectify the fuel station's price pylon faces from two Vegbilder panoramas.

Run with Blender's Python (it has numpy; the system Python has no image library):
  Blender -b --python tools/rectify_sign.py -- <crop_sw.jpg> <crop_ne.jpg> <out.png>

The inputs are 900 x 800 crops of Statens vegvesen 360 photos (NLOD), made around
the pylon from FV00281_S3D1_m07240_f1 (south-west face) and m07210_f1 (north-east
face). The corner pixels below were picked by eye in those crops. Output: one
512 x 512 image, left half the south-west face, right half the north-east face.
"""
import sys

import bpy
import numpy as np

# corners in crop pixels, y down: top-left, top-right, bottom-right, bottom-left
CORNERS = [
    [(420.0, 526.7), (556.7, 501.7), (558.3, 770.0), (426.7, 778.3)],
    [(288.3, 421.7), (421.7, 433.3), (416.7, 663.3), (280.0, 656.7)],
]
W, H = 256, 512


def homography(src, dst):
    a = []
    for (x, y), (u, v) in zip(src, dst):
        a.append([x, y, 1, 0, 0, 0, -u * x, -u * y, -u])
        a.append([0, 0, 0, x, y, 1, -v * x, -v * y, -v])
    _, _, vt = np.linalg.svd(np.array(a, dtype=np.float64))
    return vt[-1].reshape(3, 3)


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # row 0 at the top
    return px


def warp(px, corners):
    hm = homography([(0, 0), (W, 0), (W, H), (0, H)], corners)
    ys, xs = np.mgrid[0:H, 0:W]
    p = np.stack([xs + 0.5, ys + 0.5, np.ones_like(xs)], -1) @ hm.T
    sx = p[..., 0] / p[..., 2] - 0.5
    sy = p[..., 1] / p[..., 2] - 0.5
    x0 = np.clip(np.floor(sx).astype(int), 0, px.shape[1] - 2)
    y0 = np.clip(np.floor(sy).astype(int), 0, px.shape[0] - 2)
    fx = (sx - x0)[..., None]
    fy = (sy - y0)[..., None]
    return (px[y0, x0] * (1 - fx) * (1 - fy) + px[y0, x0 + 1] * fx * (1 - fy)
            + px[y0 + 1, x0] * (1 - fx) * fy + px[y0 + 1, x0 + 1] * fx * fy)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    out = np.concatenate([warp(load(a[0]), CORNERS[0]), warp(load(a[1]), CORNERS[1])], axis=1)
    out[..., 3] = 1.0
    img = bpy.data.images.new("sign", 2 * W, H, alpha=False)
    img.pixels = out[::-1].ravel()
    img.filepath_raw = a[2]
    img.file_format = "PNG"
    img.save()


main()

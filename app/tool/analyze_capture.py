"""取证图读数：不靠人眼判断「像不像 Fluent」，而是把分区亮度、边界剖面和目标色出现位置打出来。

用法：
  python analyze_capture.py capture.png --target 41,142,219 --tol 14
分区亮度看空间分层（面板 vs 画布），剖面用来定位圆角边界与底部条，
目标色搜索用来证明系统强调色真的进了界面（选中指示条、按钮底色）。
"""

import argparse
import sys
from PIL import Image


def lum(px):
    return 0.2126 * px[0] + 0.7152 * px[1] + 0.0722 * px[2]


def region_stats(img, box):
    crop = img.crop(box)
    px = list(crop.getdata())
    n = len(px)
    avg = tuple(round(sum(c[i] for c in px) / n, 1) for i in range(3))
    return avg, round(sum(lum(c) for c in px) / n, 1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("--target", default="", help="r,g,b")
    ap.add_argument("--tol", type=int, default=14)
    ap.add_argument("--regions", default="", help="name:x0,y0,x1,y1;...")
    a = ap.parse_args()

    img = Image.open(a.image).convert("RGB")
    w, h = img.size
    print(f"size={w}x{h}")

    if a.regions:
        for item in a.regions.split(";"):
            if not item:
                continue
            name, box = item.split(":")
            x0, y0, x1, y1 = [int(v) for v in box.split(",")]
            avg, l = region_stats(img, (max(0, x0), max(0, y0), min(w, x1), min(h, y1)))
            print(f"region {name}: rgb={avg} lum={l}")

    # 中部水平剖面：从左往右每 40px 取一列均值，面板与画布的分界在这里看得最清楚。
    ymid = h // 2
    row = []
    for x in range(0, w, 40):
        strip = [img.getpixel((xx, ymid)) for xx in range(x, min(x + 8, w))]
        row.append(f"{x}:{round(sum(lum(c) for c in strip) / len(strip))}")
    print("hprofile=" + " ".join(row))

    xmid = w // 2
    col = []
    for y in range(0, h, 40):
        strip = [img.getpixel((xmid, yy)) for yy in range(y, min(y + 8, h))]
        col.append(f"{y}:{round(sum(lum(c) for c in strip) / len(strip))}")
    print("vprofile=" + " ".join(col))

    if a.target:
        tr, tg, tb = [int(v) for v in a.target.split(",")]
        tol = a.tol
        found = []
        for y in range(0, h, 2):
            for x in range(0, w, 2):
                r, g, b = img.getpixel((x, y))
                if abs(r - tr) <= tol and abs(g - tg) <= tol and abs(b - tb) <= tol:
                    found.append((x, y))
        if found:
            xs = [p[0] for p in found]
            ys = [p[1] for p in found]
            print(f"target=({tr},{tg},{tb}) count={len(found)} "
                  f"bbox={min(xs)},{min(ys)},{max(xs)},{max(ys)} "
                  f"first={found[0]}")
        else:
            print(f"target=({tr},{tg},{tb}) count=0 (tol={tol})")
    return 0


if __name__ == "__main__":
    sys.exit(main())

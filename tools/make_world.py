#!/usr/bin/env python3
"""產生架空世界地圖：assets/world/provinces.png 與 scripts/campaign/world_data.gd。
需要 numpy、scipy、pillow。改了省份或海岸線後重跑： python3 tools/make_world.py

圖的 R = 省份編號（255 是海），G = 地形明暗，B = 離岸距離（畫等深線）。
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

W, H = 1120, 720
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

# 編號, 名稱, 首都省
NATIONS = ["赫利昂聯邦", "格拉姆公國", "伏洛斯聯盟", "薩維亞王國", "艾斯塔共和國", "拉岡群島同盟"]
# 名稱, 國家, x, y, 產值, 氣候(0 溫帶 1 沙漠 2 寒帶), 是否首都, 地標
P = [
    ("曙光市", 0, 165, 330, 5, 0, 1, ""), ("西風岬", 0, 95, 235, 2, 0, 0, ""), ("長穗平原", 0, 150, 440, 3, 0, 0, ""),
    ("鹽湖台地", 0, 262, 345, 2, 1, 0, ""), ("南灣", 0, 235, 535, 3, 0, 0, ""), ("鐵杉林", 0, 265, 440, 2, 0, 0, ""),
    ("格拉姆堡", 1, 365, 115, 5, 2, 1, ""), ("霜冠山", 1, 260, 95, 2, 2, 0, ""), ("黑水谷", 1, 465, 165, 3, 0, 0, ""),
    ("灰石要塞", 1, 355, 200, 3, 0, 0, "要塞"),
    ("沃洛格", 2, 935, 205, 6, 2, 1, ""), ("永凍灣", 2, 800, 80, 2, 2, 0, ""), ("白樺原", 2, 1030, 120, 2, 2, 0, ""),
    ("鋼都", 2, 880, 320, 4, 0, 0, ""), ("紅土高原", 2, 1010, 390, 2, 1, 0, ""), ("星落湖", 2, 785, 205, 3, 0, 0, ""),
    ("東門港", 2, 1055, 260, 3, 0, 0, ""),
    ("薩維亞城", 3, 690, 340, 4, 0, 1, ""), ("內海岸", 3, 595, 255, 2, 0, 0, ""), ("葡萄谷", 3, 770, 415, 3, 0, 0, ""),
    ("灰橋", 3, 610, 415, 2, 0, 0, ""), ("沙冠", 3, 695, 450, 2, 1, 0, ""),
    ("艾斯塔", 4, 935, 555, 4, 0, 1, ""), ("風車島", 4, 815, 610, 2, 0, 0, ""), ("珊瑚角", 4, 1035, 630, 2, 1, 0, ""),
    ("霧島", 4, 850, 505, 2, 0, 0, ""),
    ("拉岡港", 5, 470, 575, 3, 0, 1, ""), ("三姊妹島", 5, 365, 640, 1, 0, 0, ""), ("長矛礁", 5, 590, 620, 2, 0, 0, "砲台"),
    ("北礁", 5, 445, 465, 2, 0, 0, ""),
]
# 隔海相鄰（可以飛過去打）
SEA = [("西風岬", "霜冠山"), ("鹽湖台地", "灰石要塞"), ("黑水谷", "內海岸"), ("鐵杉林", "北礁"), ("南灣", "三姊妹島"),
       ("北礁", "拉岡港"), ("三姊妹島", "拉岡港"), ("拉岡港", "長矛礁"), ("北礁", "灰橋"), ("長矛礁", "沙冠"), ("長矛礁", "風車島"),
       ("葡萄谷", "霧島"), ("霧島", "風車島"), ("霧島", "艾斯塔"), ("風車島", "艾斯塔"), ("艾斯塔", "珊瑚角"), ("紅土高原", "珊瑚角"),
       ("紅土高原", "艾斯塔"), ("格拉姆堡", "永凍灣"), ("內海岸", "星落湖")]
BLOBS = [
    (165, 345, 150, 165), (225, 480, 110, 115), (105, 250, 85, 95), (265, 350, 80, 95),
    (360, 135, 160, 95), (262, 100, 90, 65), (455, 170, 90, 62),
    (930, 215, 190, 145), (810, 100, 120, 80), (1020, 340, 95, 140), (785, 215, 85, 85), (890, 325, 95, 70), (1035, 130, 85, 85),
    (690, 355, 120, 95), (598, 262, 68, 72), (615, 415, 75, 62), (760, 410, 80, 66), (695, 445, 75, 55),
    (935, 555, 80, 54), (815, 612, 56, 40), (1035, 630, 66, 44), (850, 505, 48, 36),
    (470, 575, 66, 46), (365, 640, 58, 34), (590, 620, 58, 38), (445, 465, 50, 40),
    (320, 615, 24, 16), (410, 660, 22, 15), (520, 520, 22, 16), (530, 660, 22, 14), (645, 580, 20, 14), (985, 500, 24, 16),
    (900, 625, 22, 16), (760, 560, 18, 14), (60, 420, 22, 18), (540, 90, 26, 16), (640, 130, 22, 18), (700, 90, 26, 16),
]
CRATERS = [(785, 222, 24), (305, 425, 30), (520, 205, 20), (960, 300, 17), (720, 385, 15)]   # 隕石坑：海灣與湖


def fbm(rng, cell, octaves=5):
    out = np.zeros((H, W))
    amp = 1.0
    for _ in range(octaves):
        g = rng.standard_normal((int(H / cell) + 4, int(W / cell) + 4))
        out += amp * nd.zoom(g, cell, order=3)[:H, :W]
        cell = max(cell / 2, 2)
        amp *= 0.52
    return out / out.std()


def main():
    rng = np.random.default_rng(2026)
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    field = np.full((H, W), -9.0)
    # 先扭曲座標再疊橢圓，海岸才有半島、峽灣，不會圓滾滾
    cx = xx + fbm(rng, 90, 5) * 17 + fbm(rng, 24, 4) * 6
    cy = yy + fbm(rng, 90, 5) * 17 + fbm(rng, 24, 4) * 6
    for x, y, rx, ry in BLOBS:
        field = np.maximum(field, 1.0 - np.hypot((cx - x) / rx, (cy - y) / ry))
    edge = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy))
    field -= np.clip((34 - edge) / 34, 0, 1) * 0.9          # 靠近圖邊逐漸沒入海中
    land = field + fbm(rng, 70, 6) * 0.13 > 0.13
    for x, y, r in CRATERS:
        d = np.hypot(xx - x, yy - y) + fbm(rng, 16, 2) * 1.2
        land &= d > r
        land |= (np.hypot(xx - x, yy - y) < 5)         # 中央峰
    land[:6] = land[-6:] = False
    land[:, :6] = land[:, -6:] = False
    lab, n = nd.label(land)
    size = nd.sum(land, lab, range(1, n + 1))
    for i, s in enumerate(size):                         # 去掉碎屑
        if s < 40:
            land[lab == i + 1] = False
    wx = xx + fbm(rng, 48, 4) * 9
    wy = yy + fbm(rng, 48, 4) * 9
    best = np.full((H, W), 1e9)
    prov = np.full((H, W), 255, np.uint8)
    for i, p in enumerate(P):
        d = np.hypot(wx - p[2], wy - p[3])
        m = d < best
        best[m] = d[m]
        prov[m] = i
    prov[~land] = 255
    # 不相連的零碎地塊併給陸上接壤的鄰省；離島保留
    for i in range(len(P)):
        lab, n = nd.label(prov == i)
        size = nd.sum(prov == i, lab, range(1, n + 1))
        for k in range(1, n + 1):
            if size[k - 1] < max(size) * 0.3:
                part = lab == k
                ring = prov[nd.binary_dilation(part, iterations=2) & ~part]
                ring = ring[(ring != 255) & (ring != i)]
                if len(ring):
                    prov[part] = np.bincount(ring).argmax()
    inland = nd.distance_transform_edt(land)
    sea = nd.distance_transform_edt(~land)
    h = nd.gaussian_filter(fbm(rng, 56, 5), 1.3) * 0.75 + np.clip(inland / 45, 0, 1.4)
    for x, y, r in CRATERS:                              # 坑緣隆起
        d = np.hypot(xx - x, yy - y)
        h += 1.3 * np.exp(-((d - r * 1.25) / 5) ** 2)
    shade = np.clip(0.55 + (h - np.roll(np.roll(h, 2, 0), 2, 1)) * 1.1, 0.12, 1.0)
    img = np.dstack([prov, (shade * 255).astype(np.uint8), np.clip(sea * 2.5, 0, 255).astype(np.uint8)])
    os.makedirs(os.path.join(ROOT, "assets/world"), exist_ok=True)
    Image.fromarray(img, "RGB").save(os.path.join(ROOT, "assets/world/provinces.png"), optimize=True)

    touch = {}
    for a, b in ((prov[:, :-1], prov[:, 1:]), (prov[:-1], prov[1:])):
        m = (a != b) & (a != 255) & (b != 255)
        for i, j in zip(a[m], b[m]):
            k = (min(i, j), max(i, j))
            touch[k] = touch.get(k, 0) + 1
    names = [p[0] for p in P]
    links = {tuple(map(int, k)) for k, c in touch.items() if c >= 8}
    sea_links = {tuple(sorted((names.index(a), names.index(b)))) for a, b in SEA} - links
    near = [sorted({b if a == i else a for a, b in links | sea_links if i in (a, b)}) for i in range(len(P))]
    out = ["class_name WorldData", "extends RefCounted", "## 由 tools/make_world.py 產生，請勿手改。", "",
           "const SIZE := Vector2i(%d, %d)" % (W, H),
           "## 名稱、原屬國、標籤位置、產值、氣候（0 溫帶 1 沙漠 2 寒帶）、是否首都、地標、相鄰省份", "const PROVINCES := ["]
    for i, p in enumerate(P):
        m = prov == i
        cy, cx = nd.center_of_mass(m)
        # 標籤放在最靠近重心、離邊界夠遠的內陸點
        d = nd.distance_transform_edt(m)
        score = d - 0.25 * np.hypot(xx - cx, yy - cy)
        ly, lx = np.unravel_index(np.argmax(score), score.shape)
        assert m.sum() > 1200, (p[0], m.sum())
        out.append('\t{"name": "%s", "nation": %d, "pos": Vector2(%d, %d), "value": %d, "climate": %d, "capital": %s, "landmark": "%s", "near": %s},'
                   % (p[0], p[1], lx, ly, p[4], p[5], "true" if p[6] else "false", p[7], near[i]))
    out += ["]", "## 隔海相鄰的省份，地圖上畫航線", "const SEA_LINKS := %s" % [list(k) for k in sorted(sea_links)], ""]
    open(os.path.join(ROOT, "scripts/campaign/world_data.gd"), "w").write("\n".join(out))
    # 連通檢查
    seen, todo = {0}, [0]
    while todo:
        for j in near[todo.pop()]:
            if j not in seen:
                seen.add(j)
                todo.append(j)
    assert len(seen) == len(P), "有省份不相連"
    print("省份", len(P), "陸上相鄰", len(links), "隔海", len(sea_links), "最小面積", min(int((prov == i).sum()) for i in range(len(P))))


main()

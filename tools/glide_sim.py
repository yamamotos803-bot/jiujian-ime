"""九键滑行解码算法的 Python 参考实现与准确率模拟。

与 Swift 版 (Packages/T9Core/Sources/T9Core/GlideDecoder.swift) 使用同一套算法和参数，
用来在没有 Mac 的情况下调参、验证效果。

用法: python tools/glide_sim.py Packages/T9Core/Sources/T9Core/Resources/dict.txt
"""
import math
import random
import sys
from collections import defaultdict

LETTER_DIGIT = {}
for d, letters in {"2": "abc", "3": "def", "4": "ghi", "5": "jkl",
                   "6": "mno", "7": "pqrs", "8": "tuv", "9": "wxyz"}.items():
    for ch in letters:
        LETTER_DIGIT[ch] = d

N = 32               # 重采样点数
END_RADIUS = 1.25    # 起止点与模板首末键的最大距离(单位: 键宽)
SIGMA = 0.18         # 几何误差的尺度（模拟调参得出）
GEO_WEIGHT = 1.0     # 几何分在总分里的权重


def center(d: str):
    i = int(d) - 1
    return (i % 3 + 0.5, i // 3 + 0.5)


def collapse(digits: str) -> str:
    out = []
    for c in digits:
        if not out or out[-1] != c:
            out.append(c)
    return "".join(out)


def to_digits(pinyin: str) -> str:
    return "".join(LETTER_DIGIT[c] for c in pinyin if c != "'")


def resample(pts, n=N):
    if len(pts) == 1:
        return [pts[0]] * n
    seg = [math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1)]
    total = sum(seg)
    if total == 0:
        return [pts[0]] * n
    step = total / (n - 1)
    out = [pts[0]]
    acc, i, cur = 0.0, 0, pts[0]
    target = step
    walked = 0.0
    while len(out) < n - 1 and i < len(seg):
        if walked + seg[i] >= target:
            t = (target - walked) / seg[i] if seg[i] else 0
            a, b = pts[i], pts[i + 1]
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            target += step
        else:
            walked += seg[i]
            i += 1
    while len(out) < n:
        out.append(pts[-1])
    return out


class Decoder:
    def __init__(self, dict_path):
        self.words = defaultdict(list)          # pinyin -> [(word, score)]
        self.templates = defaultdict(set)       # collapsed digits -> {pinyin}
        with open(dict_path, encoding="utf-8") as f:
            for line in f:
                py, word, score = line.rstrip("\n").split("\t")
                self.words[py].append((word, int(score)))
                c = collapse(to_digits(py))
                if len(c) >= 2:
                    self.templates[c].add(py)
        self.by_ends = defaultdict(list)
        for c in self.templates:
            self.by_ends[(c[0], c[-1])].append(c)
        self.cache = {}

    def template_points(self, c):
        p = self.cache.get(c)
        if p is None:
            p = resample([center(d) for d in c])
            self.cache[c] = p
        return p

    def decode(self, path, limit=20):
        pts = resample(path)
        s, e = pts[0], pts[-1]
        starts = [d for d in "23456789" if math.dist(center(d), s) <= END_RADIUS]
        ends = [d for d in "23456789" if math.dist(center(d), e) <= END_RADIUS]
        scored = []
        for a in starts:
            for b in ends:
                for c in self.by_ends.get((a, b), ()):
                    t = self.template_points(c)
                    d = sum(math.dist(p, q) for p, q in zip(pts, t)) / N
                    d += 0.5 * (math.dist(s, t[0]) + math.dist(e, t[-1]))
                    scored.append((d, c))
        scored.sort()
        return scored[:200]

    def candidates(self, path, limit=20):
        out = []
        for d, c in self.decode(path):
            geo = -(d * d) / (2 * SIGMA * SIGMA)
            for py in self.templates[c]:
                for word, score in self.words[py][:3]:
                    out.append((score / 1000 + GEO_WEIGHT * geo, word, py))
        out.sort(reverse=True)
        return out[:limit]


def synth_path(c, rng, noise=0.18):
    """模拟手指划过 c 中各键中心的轨迹: 每个转折点加噪声, 中间插值并加抖动。"""
    verts = []
    for d in c:
        x, y = center(d)
        verts.append((x + rng.gauss(0, noise), y + rng.gauss(0, noise)))
    pts = []
    for i in range(len(verts) - 1):
        a, b = verts[i], verts[i + 1]
        for k in range(8):
            t = k / 8
            pts.append((a[0] + (b[0] - a[0]) * t + rng.gauss(0, 0.03),
                        a[1] + (b[1] - a[1]) * t + rng.gauss(0, 0.03)))
    pts.append(verts[-1])
    return pts


def main():
    dec = Decoder(sys.argv[1])
    print("templates:", len(dec.templates))
    rng = random.Random(42)
    entries = [(py, w, s) for py, ws in dec.words.items() for w, s in ws
               if len(collapse(to_digits(py))) >= 2]
    entries.sort(key=lambda x: -x[2])
    sample = entries[:3000]          # 高频词更能代表日常使用
    picks = rng.sample(sample, 400)
    top1 = top5 = top10 = 0
    for py, word, _ in picks:
        cands = dec.candidates(synth_path(collapse(to_digits(py)), rng))
        words = [w for _, w, _ in cands]
        if word in words[:1]:
            top1 += 1
        if word in words[:5]:
            top5 += 1
        if word in words[:10]:
            top10 += 1
    n = len(picks)
    print(f"word top1={top1/n:.1%} top5={top5/n:.1%} top10={top10/n:.1%}")
    # 理想上限: 同一个折叠键序列下按词频排序, 目标词的名次(即几何完全正确时)
    ideal1 = ideal5 = 0
    for py, word, _ in picks:
        c = collapse(to_digits(py))
        ws = sorted(((s, w) for p in dec.templates[c] for w, s in dec.words[p]), reverse=True)
        names = [w for _, w in ws]
        ideal1 += word in names[:1]
        ideal5 += word in names[:5]
    print(f"ideal(perfect geometry) top1={ideal1/n:.1%} top5={ideal5/n:.1%}")


if __name__ == "__main__":
    main()

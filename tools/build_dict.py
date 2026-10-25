"""把 Google 拼音输入法(AOSP PinyinIME, Apache-2.0)的原始词库转换为本输入法使用的词库文件。

用法:
    python tools/build_dict.py rawdict_utf16_65105_freq.txt Packages/T9Core/Sources/T9Core/Resources/dict.txt

原始格式(UTF-16):  词 频率 标记 拼音1 拼音2 ...
输出格式(UTF-8):   拼音1'拼音2<TAB>词<TAB>整数频率   (按频率降序)
"""
import math
import sys


def main(src: str, dst: str) -> None:
    best: dict[tuple[str, str], float] = {}
    with open(src, encoding="utf-16") as f:
        for line in f:
            parts = line.split()
            if len(parts) < 4:
                continue
            word, freq, syllables = parts[0], float(parts[1]), parts[3:]
            if len(syllables) != len(word):
                continue
            pinyin = "'".join(s.lower().replace("ü", "v") for s in syllables)
            key = (pinyin, word)
            best[key] = max(best.get(key, 0.0), freq)

    rows = sorted(best.items(), key=lambda kv: -kv[1])
    with open(dst, "w", encoding="utf-8", newline="\n") as out:
        for (pinyin, word), freq in rows:
            # 压缩为整数分值，保留相对大小
            score = max(1, int(round(math.log1p(freq) * 1000)))
            out.write(f"{pinyin}\t{word}\t{score}\n")
    print(f"wrote {len(rows)} entries to {dst}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

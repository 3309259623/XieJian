#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
写简输入法 · 词典构建脚本 (Tools/build-dict.py)

在构建机上把公开词表编译成 mmap 可读的词典二进制，随 IPA 下发。
手机上绝不现场编译输入方案（上次闪退的教训）。

数据来源（许可证见 Data/LICENSES/）：
- CC-CEDICT（CC BY-SA 4.0）：词条底料，约 12.5 万条，带拼音、不带词频。
- wordfreq 中文大词表（CC BY-SA 4.0，整合了 SUBTLEX-CH 等来源）：词频底料。
  本脚本只用词形和词频两个字段；不把英文释义打进安装包。

用法：
    python3 Tools/build-dict.py [--cedict PATH] [--freq PATH] [--out PATH]
    python3 Tools/build-dict.py --download   # 重新拉取原始词表到 Data/
    python3 Tools/build-dict.py --verify     # 编完后回读验证并抽查

输出：
    Keyboard/dict.bin      词典二进制（mmap 格式，见 Engine/Sources/XieJianEngine/DictionaryFormat.md）
    Keyboard/dict-report.json  构建报告（词条数、体积、过滤统计）

二进制格式（小端，v1）：
    Header 48 字节：
        magic 8s "XJDICT01" | version u32=1 | syllableCount u32 | seqCount u32
        wordCount u32 | syllableTableOffset u32 | seqIndexOffset u32 | wordDataOffset u32
        flags u32=0 | wordOffsetsOffset u32 | reserved u32
    音节表：每音节 u8 len + utf8 字节（按字母序，ID = 序号）
    序列索引：seqCount 条 x 24 字节，按 (seqLen, seqIds) 排序：
        u8 seqLen | u8 reserved | u16[8] seqIds（未用位 0xFFFF）
        u32 wordOffset | u16 wordCount
    词条区：每词一条变长记录（4 字节对齐）：
        u8 textLen | u8 flags | u16 reserved | text bytes | f32 logFreq | padding
    词条偏移表（wordOffsetsOffset 起，wordCount+1 个 u32）：
        offsets[i] = 第 i 条词记录相对词条区起始的字节偏移；末项为词条区总长度（哨兵），
        读词时直接 O(1) 定位，无需顺序扫描。
    logFreq = log10(词频），词频缺失时用保底值 1e-7（即 -7.0）。
"""

from __future__ import annotations

import argparse
import gzip
import json
import math
import os
import re
import struct
import sys
import urllib.request

# ---------------------------------------------------------------------------
# 普通话无调音节表（约 411 个；输入用 v 表示 ü；另含 r/ng/n/m 四个边缘音节，
# 仅用于收 CC-CEDICT 里儿化/语气词条目，切分时 DP 评分自然会压低它们）
# ---------------------------------------------------------------------------
SYLLABLES = sorted([
    "a", "ai", "an", "ang", "ao",
    "ba", "bai", "ban", "bang", "bao", "bei", "ben", "beng", "bi", "bian",
    "biao", "bie", "bin", "bing", "bo", "bu",
    "ca", "cai", "can", "cang", "cao", "ce", "cen", "ceng", "cha", "chai",
    "chan", "chang", "chao", "che", "chen", "cheng", "chi", "chong", "chou",
    "chu", "chua", "chuai", "chuan", "chuang", "chui", "chun", "chuo",
    "ci", "cong", "cou", "cu", "cuan", "cui", "cun", "cuo",
    "da", "dai", "dan", "dang", "dao", "de", "dei", "den", "deng", "di",
    "dia", "dian", "diao", "die", "ding", "diu", "dong", "dou", "du",
    "duan", "dui", "dun", "duo",
    "e", "ei", "en", "eng", "er",
    "fa", "fan", "fang", "fei", "fen", "feng", "fo", "fou", "fu",
    "ga", "gai", "gan", "gang", "gao", "ge", "gei", "gen", "geng",
    "gong", "gou", "gu", "gua", "guai", "guan", "guang", "gui", "gun", "guo",
    "ha", "hai", "han", "hang", "hao", "he", "hei", "hen", "heng", "hong",
    "hou", "hu", "hua", "huai", "huan", "huang", "hui", "hun", "huo",
    "ji", "jia", "jian", "jiang", "jiao", "jie", "jin", "jing", "jiong",
    "jiu", "ju", "juan", "jue", "jun",
    "ka", "kai", "kan", "kang", "kao", "ke", "ken", "keng", "kong", "kou",
    "ku", "kua", "kuai", "kuan", "kuang", "kui", "kun", "kuo",
    "la", "lai", "lan", "lang", "lao", "le", "lei", "leng", "li", "lia",
    "lian", "liang", "liao", "lie", "lin", "ling", "liu", "lo", "long",
    "lou", "lu", "luan", "lue", "lun", "luo", "lv", "lve",
    "m", "ma", "mai", "man", "mang", "mao", "me", "mei", "men", "meng",
    "mi", "mian", "miao", "mie", "min", "ming", "miu", "mo", "mou", "mu",
    "n", "na", "nai", "nan", "nang", "nao", "ne", "nei", "nen", "neng",
    "ni", "nian", "niang", "niao", "nie", "nin", "ning", "niu", "nong",
    "nou", "nu", "nuan", "nue", "nuo", "nv", "nve", "ng",
    "o", "ou",
    "pa", "pai", "pan", "pang", "pao", "pei", "pen", "peng", "pi", "pian",
    "piao", "pie", "pin", "ping", "po", "pou", "pu",
    "qi", "qia", "qian", "qiang", "qiao", "qie", "qin", "qing", "qiong",
    "qiu", "qu", "quan", "que", "qun",
    "r", "ran", "rang", "rao", "re", "ren", "reng", "ri", "rong", "rou",
    "ru", "rua", "ruan", "rui", "run", "ruo",
    "sa", "sai", "san", "sang", "sao", "se", "sen", "seng", "sha", "shai",
    "shan", "shang", "shao", "she", "shei", "shen", "sheng", "shi", "shou",
    "shu", "shua", "shuai", "shuan", "shuang", "shui", "shun", "shuo",
    "si", "song", "sou", "su", "suan", "sui", "sun", "suo",
    "ta", "tai", "tan", "tang", "tao", "te", "tei", "teng", "ti", "tian",
    "tiao", "tie", "ting", "tong", "tou", "tu", "tuan", "tui", "tun", "tuo",
    "wa", "wai", "wan", "wang", "wei", "wen", "weng", "wo", "wu",
    "xi", "xia", "xian", "xiang", "xiao", "xie", "xin", "xing", "xiong",
    "xiu", "xu", "xuan", "xue", "xun",
    "ya", "yan", "yang", "yao", "ye", "yi", "yin", "ying", "yo", "yong",
    "you", "yu", "yuan", "yue", "yun",
    "za", "zai", "zan", "zang", "zao", "ze", "zei", "zen", "zeng", "zha",
    "zhai", "zhan", "zhang", "zhao", "zhe", "zhei", "zhen", "zheng", "zhi",
    "zhong", "zhou", "zhu", "zhua", "zhuai", "zhuan", "zhuang", "zhui",
    "zhun", "zhuo", "zi", "zong", "zou", "zu", "zuan", "zui", "zun", "zuo",
])
SYLLABLE_ID = {s: i for i, s in enumerate(SYLLABLES)}

CEDICT_URL = "https://www.mdbg.net/chinese/export/cedict/cedict_1_0_ts_utf-8_mdbg.txt.gz"
FREQ_FLOOR = 1e-7          # 词频缺失时的保底值
LOG_FREQ_FLOOR = math.log10(FREQ_FLOOR)   # -7.0
MAX_WORD_CHARS = 8
MAX_SEQ_LEN = 8

_CJK_RE = re.compile(r"^[\u3400-\u4dbf\u4e00-\u9fff\u20000-\u2a6df·]+$")
_CEDICT_LINE_RE = re.compile(r"^(\S+) (\S+) \[([^\]]+)\] /(.*)/\s*$")


def is_cjk_word(word: str) -> bool:
    return bool(_CJK_RE.match(word))


def normalize_pinyin_token(token: str):
    """'ni3' -> 'ni'；'nu:3' -> 'nv'；'r5' -> 'r'。返回 None 表示非法。"""
    token = token.strip().lower().replace("ü", "v").replace("u:", "v")
    if token and token[-1].isdigit():
        token = token[:-1]
    if token in SYLLABLE_ID:
        return token
    return None


def parse_cedict(path: str):
    """读 CC-CEDICT，返回 {(simp, syllable_tuple): True} 与统计。"""
    stats = {"total": 0, "kept": 0, "drop_non_cjk": 0, "drop_too_long": 0,
             "drop_syl_mismatch": 0, "drop_bad_syllable": 0}
    entries = {}  # (simp, syl_tuple) -> True
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8", errors="strict") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            stats["total"] += 1
            m = _CEDICT_LINE_RE.match(line)
            if not m:
                stats["drop_non_cjk"] += 1
                continue
            simp = m.group(2)
            pinyin_raw = m.group(3)
            if not is_cjk_word(simp):
                stats["drop_non_cjk"] += 1
                continue
            if len(simp) > MAX_WORD_CHARS:
                stats["drop_too_long"] += 1
                continue
            syls = []
            ok = True
            for tok in pinyin_raw.split():
                s = normalize_pinyin_token(tok)
                if s is None:
                    ok = False
                    break
                syls.append(s)
            if not ok:
                stats["drop_bad_syllable"] += 1
                continue
            if len(syls) != len(simp):
                stats["drop_syl_mismatch"] += 1
                continue
            entries[(simp, tuple(syls))] = True
            stats["kept"] += 1
    return entries, stats


def load_freq(path: str):
    """读 wordfreq 词表：每行 '词\\t词频'。返回 {词: 词频}。"""
    freq = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line:
                continue
            parts = line.split("\t")
            if len(parts) != 2:
                continue
            try:
                freq[parts[0]] = float(parts[1])
            except ValueError:
                continue
    return freq


def load_custom_words(path: str):
    """读自造词：每行 '词 音节1 音节2 ...'，如 '写简 xie jian'。返回 [(词, 音节元组)]。"""
    words = []
    if not os.path.exists(path):
        return words
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if len(parts) < 2:
                continue
            simp, syls = parts[0], parts[1:]
            if not is_cjk_word(simp) or len(simp) > MAX_WORD_CHARS:
                continue
            if len(syls) != len(simp):
                continue
            norm = [normalize_pinyin_token(t) for t in syls]
            if any(s is None for s in norm):
                continue
            words.append((simp, tuple(norm)))
    return words


def build_binary(entries, freq, out_path: str):
    """把词条写成 mmap 二进制；返回报告 dict。"""
    # 1) 词 -> 最高词频（同一词多个读音时，每个读音各挂一次，词频相同）
    word_freq = {}
    for (simp, _syls) in entries:
        f = freq.get(simp)
        if f is None or f <= 0:
            f = FREQ_FLOOR
        if simp not in word_freq or f > word_freq[simp]:
            word_freq[simp] = f

    # 2) 按音节序列分组：seq -> [(词, logFreq)]，按 logFreq 降序
    seq_map = {}
    for (simp, syls) in entries:
        seq = tuple(SYLLABLE_ID[s] for s in syls)
        logf = math.log10(word_freq[simp])
        seq_map.setdefault(seq, []).append((simp, logf))
    for seq in seq_map:
        seq_map[seq].sort(key=lambda t: -t[1])

    seqs_sorted = sorted(seq_map.keys(), key=lambda s: (len(s), s))
    word_count = sum(len(v) for v in seq_map.values())

    # 3) 写二进制：先拼各区，再算偏移写头部
    header_size = 48
    syl_table = b"".join(
        struct.pack("<B", len(s.encode("utf-8"))) + s.encode("utf-8")
        for s in SYLLABLES
    )
    seq_records = bytearray()
    word_blob = bytearray()
    word_offsets = []  # 每条词记录相对词条区起始的偏移
    word_pos = 0
    for seq in seqs_sorted:
        words = seq_map[seq]
        ids = list(seq) + [0xFFFF] * (MAX_SEQ_LEN - len(seq))
        seq_records += struct.pack(
            "<BB8HIH", len(seq), 0, *ids, word_pos, len(words),
        )
        for text, logf in words:
            word_offsets.append(len(word_blob))
            tb = text.encode("utf-8")
            rec = struct.pack("<BBH", len(tb), 0, 0) + tb + struct.pack("<f", logf)
            pad = (-len(rec)) % 4
            rec += b"\0" * pad
            word_blob += rec
            word_pos += 1
    word_offsets.append(len(word_blob))  # 哨兵
    offsets_blob = struct.pack(f"<{len(word_offsets)}I", *word_offsets)

    syl_offset = header_size
    seq_offset = syl_offset + len(syl_table)
    word_offset = seq_offset + len(seq_records)
    offsets_offset = word_offset + len(word_blob)

    out = bytearray()
    out += struct.pack(
        "<8s10I", b"XJDICT01", 1, len(SYLLABLES), len(seqs_sorted),
        word_count, syl_offset, seq_offset, word_offset, 0, offsets_offset, 0,
    )
    assert len(out) == header_size, len(out)
    out += syl_table
    out += seq_records
    out += word_blob
    out += offsets_blob
    assert len(out) == offsets_offset + len(offsets_blob)

    with open(out_path, "wb") as f:
        f.write(out)

    report = {
        "format_version": 1,
        "syllable_count": len(SYLLABLES),
        "sequence_count": len(seqs_sorted),
        "word_count": word_count,
        "file_size": len(out),
        "file_size_mb": round(len(out) / 1024 / 1024, 2),
    }
    return report


def download_sources(data_dir: str):
    """重新拉取原始词表（Codemagic 构建机上用；本地一般直接用已提交的 Data/ 文件）。"""
    os.makedirs(data_dir, exist_ok=True)
    cedict_gz = os.path.join(data_dir, "cedict_1_0_ts_utf-8_mdbg.txt.gz")
    print("downloading CC-CEDICT ...")
    urllib.request.urlretrieve(CEDICT_URL, cedict_gz)
    print("downloading wordfreq ...")
    import subprocess
    subprocess.check_call([sys.executable, "-m", "pip", "install", "--quiet",
                           "--break-system-packages", "wordfreq"])
    from wordfreq import get_frequency_dict
    d = get_frequency_dict("zh", wordlist="large")
    items = sorted(d.items(), key=lambda kv: -kv[1])
    with open(os.path.join(data_dir, "wordfreq_zh.txt"), "w", encoding="utf-8") as f:
        for w, fr in items:
            f.write(f"{w}\t{fr:.10g}\n")
    print("downloaded", len(items), "wordfreq entries")


def verify_binary(path: str, checks):
    """回读 dict.bin，用二分查找抽查几个序列。返回 (通过数， 失败列表）。"""
    import bisect
    with open(path, "rb") as f:
        data = f.read()
    magic, ver, syl_n, seq_n, word_n, syl_off, seq_off, word_off = struct.unpack_from(
        "<8s7I", data, 0)
    assert magic == b"XJDICT01", magic
    offsets_off = struct.unpack_from("<I", data, 40)[0]
    # 校验偏移表：逐条解析，偏移必须单调递增；表尾必须等于文件末尾
    offs = struct.unpack_from(f"<{word_n + 1}I", data, offsets_off)
    assert offs[0] == 0 and all(b > a for a, b in zip(offs, offs[1:])), "offsets not monotonic"
    assert offsets_off + 4 * (word_n + 1) == len(data), "offsets table does not end at EOF"
    # 音节表
    syls = []
    p = syl_off
    for _ in range(syl_n):
        ln = data[p]
        p += 1
        syls.append(data[p:p + ln].decode("utf-8"))
        p += ln
    syl_id = {s: i for i, s in enumerate(syls)}

    def seq_key(seq_ids):
        return (len(seq_ids), tuple(seq_ids))

    keys = []
    for i in range(seq_n):
        rec = data[seq_off + i * 24: seq_off + (i + 1) * 24]
        ln = rec[0]
        ids = struct.unpack_from("<8H", rec, 2)
        keys.append((ln, ids[:ln]))
    assert keys == sorted(keys, key=lambda k: (k[0], k[1])), "seq index not sorted"

    def lookup(seq):
        ids = tuple(syl_id[s] for s in seq)
        key = (len(ids), ids)
        i = bisect.bisect_left(keys, key)
        if i < len(keys) and keys[i] == key:
            rec = data[seq_off + i * 24: seq_off + (i + 1) * 24]
            woff, wcnt = struct.unpack_from("<IH", rec, 18)
            # 找到词条起始偏移：顺序扫描 word 区累计
            return woff, wcnt
        return None

    def words_at(woff, wcnt):
        # 用偏移表 O(1) 定位每条词记录
        out = []
        for k in range(wcnt):
            p = word_off + offs[woff + k]
            ln = data[p]
            text = data[p + 4:p + 4 + ln].decode("utf-8")
            logf = struct.unpack_from("<f", data, p + 4 + ln)[0]
            out.append((text, round(logf, 2)))
        return out

    passed, failed = 0, []
    for seq, expect_first in checks:
        hit = lookup(seq)
        if hit is None:
            failed.append((seq, "not found"))
            continue
        words = words_at(*hit)
        tops = [w for w, _ in words[:5]]
        if expect_first in tops:
            passed += 1
        else:
            failed.append((seq, f"top5={tops}, want {expect_first}"))
    return passed, failed


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    proj = os.path.dirname(here)
    ap = argparse.ArgumentParser(description="写简词典构建脚本")
    ap.add_argument("--cedict", default=os.path.join(proj, "Data", "cedict_1_0_ts_utf-8_mdbg.txt.gz"))
    ap.add_argument("--freq", default=os.path.join(proj, "Data", "wordfreq_zh.txt"))
    ap.add_argument("--out", default=os.path.join(proj, "Keyboard", "dict.bin"))
    ap.add_argument("--download", action="store_true", help="重新拉取原始词表到 Data/")
    ap.add_argument("--verify", action="store_true", help="编完后回读验证")
    args = ap.parse_args()

    if args.download:
        download_sources(os.path.join(proj, "Data"))

    print(f"SYLLABLES: {len(SYLLABLES)}")
    entries, stats = parse_cedict(args.cedict)
    print("CEDICT:", stats)
    freq = load_freq(args.freq)
    print(f"FREQ: {len(freq)} entries from {args.freq}")

    # 过滤：3 字以上且词频表里没有的词先砍掉（单字、双字全量保留）
    before = len(entries)
    entries = {(w, s): True for (w, s) in entries
               if len(w) < 3 or w in freq}
    print(f"FILTER: {before} -> {len(entries)} entries "
          f"(dropped {before - len(entries)} long words without frequency)")

    # 自造词（Data/custom-words.txt）：项目专有词，如“写简”，给一个常用词级别的词频
    custom_path = os.path.join(proj, "Data", "custom-words.txt")
    custom = load_custom_words(custom_path)
    for simp, syls in custom:
        entries[(simp, syls)] = True
        freq.setdefault(simp, 1e-3)
    print(f"CUSTOM: {len(custom)} words from {custom_path}")

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    report = build_binary(entries, freq, args.out)
    print("BUILT:", args.out, report)

    report_path = os.path.join(os.path.dirname(args.out), "dict-report.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump({**report, "cedict_stats": stats}, f, ensure_ascii=False, indent=2)
    print("REPORT:", report_path)

    if args.verify:
        checks = [
            (("zhong", "guo"), "中国"),
            (("ni", "hao"), "你好"),
            (("wo",), "我"),
            (("de",), "的"),
            (("shi", "jie"), "世界"),
            (("xie", "jian"), "写简"),   # 可能不在词库里，允许失败
        ]
        passed, failed = verify_binary(args.out, checks)
        print(f"VERIFY: {passed}/{len(checks)} passed; failed={failed}")
        if failed and not any(seq == ("xie", "jian") for seq, _ in failed):
            sys.exit(1)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

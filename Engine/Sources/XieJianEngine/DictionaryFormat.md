# 词典二进制格式 v1（`dict.bin`）

构建脚本 `Tools/build-dict.py` 的输出；读取实现见
`Engine/Sources/XieJianEngine/Dictionary.swift`。**两边改一处必须同步改另一处，
并把 `format_version` 升版。**

## 总体布局（全部小端序）

```
+------------------+----------------+----------------+------------------+
| 头部 48 字节     | 音节表         | 序列索引       | 词条区           |
|                  | (变长)         | (24 字节/条)   | (变长，4 字节对齐)|
+------------------+----------------+----------------+------------------+
| 词条偏移表 (wordCount+1 个 u32，文件尾)                              |
+---------------------------------------------------------------------+
```

文件总大小约 3.5 MB（v1：3,622,669 字节）。

> **读取端注意**：音节表是变长的，序列索引、词条区、偏移表的起始偏移
> 不保证 4 字节对齐（v1 实测三者都是 1 mod 4）。Swift 里读多字节字段
> 必须用 `loadUnaligned(fromByteOffset:as:)`，`load(as:)` 在 ARM64 上
> 遇到未对齐地址会直接崩溃（2026-12-06 构建 #2 的教训）。

## 头部（48 字节，`struct.pack("<8s10I")`）

| 偏移 | 类型 | 字段 | v1 取值 |
|-----|------|------|---------|
| 0 | 8s | magic | `"XJDICT01"` |
| 8 | u32 | version | 1 |
| 12 | u32 | syllableCount | 416 |
| 16 | u32 | seqCount | 64,970 |
| 20 | u32 | wordCount | 99,558 |
| 24 | u32 | syllableTableOffset | 48 |
| 28 | u32 | seqIndexOffset | 音节表之后 |
| 32 | u32 | wordDataOffset | 序列索引之后 |
| 36 | u32 | flags | 0（保留） |
| 40 | u32 | wordOffsetsOffset | 词条区之后 |
| 44 | u32 | reserved | 0 |

## 音节表

每音节：u8 长度 + UTF-8 字节。按字母序排列，**下标即音节 ID**（与
`Engine/Sources/XieJianEngine/Syllables.swift` 的 `allSyllables` 逐字一致，
构建脚本生成后由 `build-dict.py --verify` 校验）。
输入用 `v` 表示 ü；另含 `r` / `ng` / `n` / `m` 四个边缘音节（仅收儿化/语气词条目）。

## 序列索引（每条 24 字节，`struct.pack("<BB8HIH")`）

| 偏移 | 类型 | 字段 |
|-----|------|------|
| 0 | u8 | seqLen（1–8） |
| 1 | u8 | reserved |
| 2 | u16[8] | 音节 ID，未用位填 `0xFFFF` |
| 18 | u32 | wordOffset（词条的全局下标） |
| 22 | u16 | wordCount（该序列的词条数） |

记录按 `(seqLen, 音节 ID 字典序)` 排序，因此可用二分查找定位序列。

## 词条区

每条词记录（`struct.pack("<BBH") + UTF-8 文本 + struct.pack("<f")`，
末尾补 0 到 4 字节对齐）：

| 偏移 | 类型 | 字段 |
|-----|------|------|
| 0 | u8 | textLen（UTF-8 字节数） |
| 1 | u8 | flags（0，保留） |
| 2 | u16 | reserved |
| 4 | bytes | 汉字文本（UTF-8） |
| 4 + textLen | f32 | logFreq = log10(词频） |

同一序列的词条按词频降序排列。logFreq 来自 wordfreq（`get_frequency_dict('zh',
wordlist='large')`）；CC-CEDICT 里有、wordfreq 里没有的词用下限 `1e-7`（即 −7.0）。

## 词条偏移表（文件尾）

`wordCount + 1` 个 u32：`offsets[i]` = 第 i 条词记录相对词条区起始的字节偏移，
末项为词条区总长度（哨兵）。读词条时 O(1) 定位，不用顺序扫描。

## 构建脚本用法

```bash
# 用仓库里已提交的 Data/ 原料重新编译（Codemagic 构建机上跑这条）
python3 Tools/build-dict.py --verify
# 输出 Keyboard/dict.bin + Keyboard/dict-report.json

# 只校验现有 dict.bin（不重新编译）
python3 Tools/build-dict.py --verify --out Keyboard/dict.bin

# 重新下载原料再编译（需要联网）
python3 Tools/build-dict.py --download --verify
```

`--verify` 会做 6 组查词断言（zhongguo→中国、nihao→你好、wo→我、de→的、
shijie→世界、xiejian→写简），任一失败即退出非零。

## 数据来源与许可证

- CC-CEDICT（CC BY-SA 4.0）：词条 + 拼音，约 12.5 万条。
- wordfreq（CC BY-SA 4.0，聚合 SUBTLEX-CH 等语料）：词频。
- 署名在主 App「关于」页和仓库 README 里；不要用 Rime 各发行版词库、
  搜狗/QQ/百度词库，也不要抄仓输入法任何代码数据。

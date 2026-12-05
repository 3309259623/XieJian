# 写简（XieJian）

全新 iOS 中文拼音输入法。第一版只做**简体中文全拼**：一个自定义键盘扩展 +
一个主 App（设置、启用向导、用户词库管理）。不抄 Rime、不抄仓输入法代码，
引擎全部自己写；词库底料只用许可证清晰的公开词表数据。

**0.2.0（2026-12-06）**：键盘照原生布局重做 + 液态玻璃（iOS 26+ UIGlassEffect，
低版本回退系统材质）+ 拼音以 marked text 显示在输入框里；主 App 照 Lokey
体验台重做（底部液态玻璃 Tab 栏：体验台 / 手感设置 / 词库数据 / 隐私与安全）；
新增邻键纠错、首排上滑数字、长按空格移光标、双空格句号、括号自动闭合、
日期时间候选、表情旗帜联想、快捷短语、长按候选删词、备份导出/恢复；
修了 Beam 尾巴惩罚（`xiejian` 首选错成别的词的问题，见 CHECKLIST §3-22）。
没做的 Lokey 功能：26 键滑行输入、九宫格/双拼、盲打热区云图与热区自适应校准、
Pro 付费墙、英文首字母自动大写、单手键盘/横屏分拆、简繁输出、外部词库包导入、
Rime 词库导入/同步。

- Bundle ID：`dev.xiejian.app.XieJian`
- App Group：`group.dev.xiejian.app.XieJian`
- 部署目标：iOS 16.0
- 版本：0.2.0（build 1）
- 安装方式：自签安装，不走 App Store（代码仍按 App Store 规则写，不用私有 API）

## 目录结构

```
XieJian.xcodeproj            # 工程（主 App target「XieJian」+ 键盘扩展 target「XieJianKeyboard」）
├── App/                    # 主 App target（SwiftUI）
│   ├── XieJianApp.swift    # 入口
│   ├── Models/
│   │   └── SettingsStore.swift   # 与键盘扩展共用的设置（App Group UserDefaults）
│   ├── Views/
│   │   ├── ContentView.swift     # 首页：底部液态玻璃 Tab 栏（体验台 / 手感设置 / 词库数据 / 隐私与安全）
│   │   ├── ExperienceView.swift  # 体验台：Hero 卡 + 数据格 + 实时试打台 + 快捷手势
│   │   ├── SetupWizardView.swift # 启用向导：添加键盘 / 完全访问 / 麦克风
│   │   ├── SettingsView.swift    # 手感设置：震动样式/强度、候选字号、按键预览、表情键、常驻标点、邻键纠错、快捷手势、智能候选、简拼、候选数、自学习、主题
│   │   ├── VoiceSettingsView.swift # 语音输入（第二阶段占位页）
│   │   ├── UserWordsView.swift   # 词库数据：同步状态、基础词库信息、个人词库、快捷短语、备份导出/恢复
│   │   ├── PrivacyView.swift     # 隐私与安全：GitHub 公开仓库、引擎技术规格、开源致谢、隐私声明
│   │   └── FAQView.swift         # 常见问题
│   ├── Info.plist
│   ├── XieJian.entitlements      # App Group
│   └── Assets.xcassets/          # AppIcon + AccentColor（#0A84FF）
├── Keyboard/               # 键盘扩展 target（.appex）
│   ├── KeyboardViewController.swift  # UIInputViewController 子类，唯一入口
│   ├── Views/              # KeyboardView / KeyButton / CandidateBarView / SymbolsView
│   ├── Info.plist          # NSExtension: com.apple.keyboard-service
│   ├── Keyboard.entitlements       # App Group
│   └── dict.bin            # 构建机上编好的词典二进制（mmap 读取，不进源码编译）
├── Engine/                 # 拼音引擎（Swift Package，供 swift test；Xcode 工程里
│   │                       # 7 个 .swift 文件直接编进两个 target，见 CHECKLIST）
│   ├── Package.swift
│   ├── Sources/XieJianEngine/  # Syllables / Settings / Dictionary / Fuzzy /
│   │                       # Segmentation / UserLearning / PinyinEngine / DictionaryFormat.md
│   └── Tests/XieJianEngineTests/ # EngineTests.swift（swift test，23 个测试）
├── Tools/
│   ├── build-dict.py       # 构建时把公开词表编译成词典二进制
│   └── gen-project.py      # 生成 XieJian.xcodeproj 的脚手架脚本（首次建工程用）
├── Data/                   # 原始词表（构建时输入，不进安装包）
│   ├── cedict_1_0_ts_utf-8_mdbg.txt.gz  # CC-CEDICT
│   ├── wordfreq_zh.txt     # wordfreq 中文词频（整合 SUBTLEX-CH）
│   ├── custom-words.txt    # 人工加词（如：写简 xie jian）
│   └── LICENSES/           # 各数据源许可证全文与致谢
├── CHECKLIST.md            # 自查清单（每个文件的作用、关键 API 版本、已知风险）
└── codemagic.yaml          # Codemagic 构建配置（手动触发）
```

## 词典怎么编

词典**只在构建机上编，绝不在手机上编**（上一个 fork 首次启动在手机上编译
输入方案，词库大、耗时久，系统直接把 App 杀掉导致闪退）。

```
python3 Tools/build-dict.py --verify
```

流程：读 CC-CEDICT 解析出（简体词形、拼音音节序列）→ 过滤（去纯英文/纯符号、
繁体独有、词长 > 8 字、生僻低频词）→ 与 SUBTLEX-CH / wordfreq 按简体词形 join
得词频（缺失给保底低频）→ 词频取对数 → 生成音节 Trie + 词典二进制
`Keyboard/dict.bin`（mmap 格式）与构建报告 `Keyboard/dict-report.json`。

数据来源与许可证：

| 来源 | 用途 | 许可证 |
|---|---|---|
| CC-CEDICT | 词条底料，约 12.5 万条 | CC BY-SA 4.0 |
| wordfreq 中文词频（整合 SUBTLEX-CH） | 词频底料，排序依据 | CC BY-SA 4.0 |
| SUBTLEX-CH（Cai & Brysbaert 2010） | 词频来源 | 论文 CC BY 4.0 |

编译后的词典数据以 CC BY-SA 4.0 分发，App 内「关于」页与仓库 `Data/LICENSES/`
放署名与许可证说明；**数据用 CC BY-SA 不等于 App 代码也要开源**（数据与代码分开）。
构建脚本不把英文释义打进安装包。

## Codemagic 怎么编

`codemagic.yaml`，workflow `xiejian-unsigned-ipa`，`mac_mini_m2`，`xcode: latest`，
单次最长 60 分钟，**手动触发**（不配自动触发，避免误编）。步骤：

1. `python3 Tools/build-dict.py --verify` —— 构建机上编译词典并回读验证。
2. `cd Engine && swift test` —— 引擎单元测试（词典加载、查词、切分、模糊音、
   简拼、自学习、用户词）。
3. `xcodebuild archive … CODE_SIGNING_ALLOWED=NO` —— 编未签名包。
4. ad-hoc 签名：先签 appex 里的 dylib（如果有），再签 appex，最后签 .app
   （`codesign -f -s -`）。
5. 校验：主 App 与 appex 的 `CFBundleDisplayName` 都是「写简」；
   `PlugIns/XieJianKeyboard.appex` 里有 `dict.bin`。
6. 打包 IPA：建 `Payload` 目录、拷 `.app`、zip 成 `XieJian-unsigned.ipa`。

产物：`XieJian-unsigned.ipa`、`XieJian.xcarchive.tgz`（可选，排障用）。
发版：在仓库发正式 Release（如 `v0.1.0`）挂上未签名 IPA，再加进 ESign 软件源
「徐州的软件源」。

## App Group 自签风险（必读）

主 App 与键盘扩展通过 App Group `group.dev.xiejian.app.XieJian` 共享设置
（`UserDefaults(suiteName:)`）与文件（`user-learning.json`、`heartbeat.json`）。

**自签安装时，App Group 需要签名用的证书描述文件包含该 group，否则共享容器
不可用。** ad-hoc 签名（`codesign -f -s -`）不带 entitlements，装上后：

- 设置改动只存在各进程自己的 `UserDefaults.standard` 里，主 App 改的键盘读不到；
- 启用向导读不到 `heartbeat.json`，永远显示「尚未添加键盘」；
- 用户词库、自学习同步全部失效（键盘只做内存内学习，当次会话有效）。

代码里已做退回处理：拿不到 suite 时用 `UserDefaults.standard`，读不到心跳文件
时显示「尚未添加键盘」。**要让共享容器真正工作，签名时必须用包含该 App Group
的描述文件**（Apple Developer 账号里建 App Group 并勾进描述文件），或改用
ESign 注入带 group 的描述文件重签。正式上架前也要在 App Store Connect 里配好
同一个 group。

## 第一版包含什么 / 不包含什么

包含（0.1.0）：

- 全拼输入：音节 Trie + DP 切分、查词、排序（词频 + 简拼 + 模糊音基础组）
- 26 键键盘、候选栏、退格/空格/回车/123/地球仪、数字符号页（含隔音符 `'` 键）、
  按键预览与震动
- 主 App：启用向导（添加键盘、完全访问状态、麦克风）、输入设置
  （模糊音、简拼、候选数、按键音/震动、自学习开关、清除学习数据、深色/浅色主题）、
  用户词库管理（查看、删除、新增自造词）、关于、常见问题
- 自学习：内存 + 共享容器（完全访问时）双路径；自造词按拼音可查出

不包含（第二阶段）：

- 语音输入（键盘藏浏览器采音 + 苹果端侧识别；主 App 里已留语音设置页占位，
  可提前授权麦克风备用）
- 双拼、五笔、手写等其他输入方式
- 联想（上屏后预测下一个词）、按键纠错、长按符号
- 用户词库导入/导出、自定义短语、词典增量更新

## 本地开发注意

本地没有 Mac/Swift 工具链，**不能在本地编译验证**；每次改完都走 Codemagic 编，
编完下 IPA 验（显示名、包名、词典文件在不在、能不能装）。
词典构建脚本 `build-dict.py` 是纯 Python，可以在本地先跑通，保证 Codemagic 上不翻车。

# 写简（XieJian）

全新 iOS 中文拼音输入法。第一版只做**简体中文全拼**：一个自定义键盘扩展 +
一个主 App（设置、启用向导、用户词库管理）。输入引擎用 librime，词库用
雾凇拼音 rime-ice；Swift 层只做桥接与本地增强（快捷短语、自造词、日期、
表情、邻键纠错）。

**0.3.0（2026-12-06）**：引擎换成 librime 1.18.0 + 雾凇拼音 rime-ice
2026.06.30（187.4 万词）；自研引擎与 CC-CEDICT 自编词典全部废弃；其余 UI
与功能与 0.2.0 一致（键盘照原生布局 + 液态玻璃、主 App 照 Lokey 体验台
四页、邻键纠错、首排上滑数字、长按空格移光标、双空格句号、括号自动闭合、
日期时间候选、表情旗帜联想、快捷短语、长按候选删词、备份导出/恢复）。
没做的 Lokey 功能：26 键滑行输入、九宫格/双拼、盲打热区云图与热区自适应校准、
Pro 付费墙、英文首字母自动大写、单手键盘/横屏分拆、简繁输出、外部词库包导入、
Rime 词库导入/同步。

- Bundle ID：`dev.xiejian.app.XieJian`
- App Group：`group.dev.xiejian.app.XieJian`
- 部署目标：iOS 16.0
- 版本：0.3.0（build 1）
- 引擎：librime 1.18.0（BSD-3-Clause）+ 雾凇拼音 rime-ice 2026.06.30（GPL-3.0）
- IPA：约 50–70 MB（0.2.0 是 1.4 MB；build/ 约 41 MB + librime 静态库）
- 安装方式：自签安装，不走 App Store（代码仍按 App Store 规则写，不用私有 API）

## 0.3.0 相对 0.2.0 改了什么

改了（只改引擎层）：

- 输入引擎：自研引擎（音节 Trie + DP 切分 + 查词 + 排序）→ librime 1.18.0
  （C 桥接 `Keyboard/Rime/RimeBridge.h/.c` + Swift 引擎层
  `Keyboard/Rime/RimeEngine.swift`），静态库只链键盘扩展
- 词库：CC-CEDICT + wordfreq 自编 `dict.bin`（3.5 MB）→ 雾凇拼音 rime-ice
  2026.06.30，构建机上 `rime_deployer` 预编成 `build/`（14 个
  `.table.bin`/`.prism.bin`，约 41 MB），随 appex 下发
- 用户词：`user-learning.json` 里的自造词路径 → 共享容器
  `RimeData/custom_phrase.txt`（`词<Tab>编码`，`# 写简用户词` 标记之后是用户词）
- 备份：合并 JSON → `custom_phrase.txt` 全文 + `shortcuts.json`
- 模糊音：Swift 层展开 → 出厂 schema 已编入 7 组默认规则 + `setFuzzy`
  改写 user 目录 schema（待真机验证）
- 邻键纠错：引擎内回退 → Swift 层 scratch session，主 session 无候选时才补查
- IPA：1.4 MB → 约 50–70 MB

没改：键盘布局、液态玻璃、四个 App 页、全部手感设置与快捷手势、快捷短语、
日期/表情候选、长按候选删词。

没做什么（不在 0.3.0 里）：

- 语音输入仍是第二阶段
- 9 键/双拼不在本版
- 简繁输出开关仍是 Rime 自带 traditionalization，不在本版 UI 里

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
│   ├── Rime/               # Rime 桥接（只编进键盘扩展）
│   │   ├── RimeBridge.h / RimeBridge.c   # 纯 C 桥接，包 rime_api.h
│   │   └── RimeEngine.swift  # Swift 引擎层：数据拷贝、候选组装、设置应用
│   ├── Views/              # KeyboardView / KeyButton / CandidateBarView / SymbolsView
│   ├── Info.plist          # NSExtension: com.apple.keyboard-service
│   └── Keyboard.entitlements       # App Group
├── Vendor/                 # 构建机现场下载，不进仓库
│   └── librime-static.xcframework/  # ghostflyby 预编译 librime 1.18.0 静态库
├── RimeData/               # 构建机现场生成，不进仓库：rime-ice 源码 + build/
├── Engine/                 # 已废弃：自研引擎，不再编进任何 target，文件留磁盘待删
├── Tools/
│   ├── gen-project.py      # 生成 XieJian.xcodeproj 的脚手架脚本（首次建工程用）
│   └── build-dict.py       # 已废弃：CC-CEDICT 词典构建脚本，不再构建
├── Data/                   # 已废弃：旧词典原料，不再构建
├── CHECKLIST.md            # 自查清单（每个文件的作用、关键 API 版本、已知风险）
└── codemagic.yaml          # Codemagic 构建配置（手动触发）
```

## 词库怎么编（Rime 数据管线）

词库**只在构建机上编，绝不在手机上编**（上一个 fork 首次启动在手机上编译
输入方案，词库大、耗时久，系统直接把 App 杀掉导致闪退）。

```
# 构建机（Codemagic）上：
# 1. 下载 librime 预编译静态库 → Vendor/
# 2. 下载 rime-ice 2026.06.30 full.zip → RimeData/
# 3. 打补丁：rime_ice.schema.yaml 取消注释 10 行模糊音 derive；
#    default.yaml page_size 5 → 10；写 RimeData/rime-ice.version
# 4. rime_deployer 部署 → RimeData/build/（14 个 .table.bin/.prism.bin，约 41 MB）
# 5. RimeData/ 文件夹引用进 XieJianKeyboard.appex
```

词条实数（从源码数的）：8105 8,610 + base 542,853 + ext 339,327 +
tencent 981,936 + others 883 = 合计 1,873,609 条（展示写 187.4 万词）。

实验构建 rime-data-build #1（2026-12-06 06:16，1 分 34 秒）已验证：
Homebrew 的 librime 1.18.0 自带 `rime_deployer`（不带 Lua）照样能部署
rime-ice 2026.06.30——部署不需要 Lua 组件注册。

## 许可证

| 项目 | 用途 | 许可证 | 链接 |
|---|---|---|---|
| librime 1.18.0 | 输入法引擎（预编译静态库 ghostflyby/librime-xcframework 1.18.0-pack.0.0.0） | BSD-3-Clause | https://github.com/rime/librime |
| 雾凇拼音 rime-ice 2026.06.30 | 词库与输入方案（默认方案 rime_ice） | GPL-3.0 | https://github.com/iDvel/rime-ice |
| OpenCC | 简繁转换（rime-ice 自带，traditionalization 开关；本版 UI 不暴露） | Apache-2.0 | https://github.com/BYVoid/OpenCC |

App 内「关于」页与仓库放上述许可证全文与致谢；分发物（IPA）里含 GPL-3.0
的词库数据与方案文件，保留原作者信息。

## Codemagic 怎么编

`codemagic.yaml`，workflow `xiejian-unsigned-ipa`，`mac_mini_m2`，`xcode: latest`，
单次最长 60 分钟，**手动触发**（不配自动触发，避免误编）。步骤：

1. 下载 librime 预编译静态库（`Vendor/`，构建机现场下载，不进仓库）。
2. 下载 rime-ice 2026.06.30 + 打补丁（10 行模糊音 derive、`page_size` 5→10、
   写 `rime-ice.version`）。
3. `rime_deployer` 部署，生成 `RimeData/build/`；部署后删原始 YAML 词典与
   用不上的方案文件。
4. `xcodebuild archive … CODE_SIGNING_ALLOWED=NO` —— 编未签名包。
5. ad-hoc 签名：先签 appex 里的 dylib（如果有），再签 appex，最后签 .app
   （`codesign -f -s -`）。
6. 校验：主 App 与 appex 的 `CFBundleDisplayName` 都是「写简」；
   `PlugIns/XieJianKeyboard.appex` 里有 `RimeData/`（含 `build/` 与
   `rime-ice.version`）。
7. 打包 IPA：建 `Payload` 目录、拷 `.app`、zip 成 `XieJian-unsigned.ipa`。

产物：`XieJian-unsigned.ipa`、`XieJian.xcarchive.tgz`（可选，排障用）。
发版：在仓库发正式 Release（如 `v0.3.0`）挂上未签名 IPA，再加进 ESign 软件源
「徐州的软件源」。

## App Group 自签风险（必读）

主 App 与键盘扩展通过 App Group `group.dev.xiejian.app.XieJian` 共享设置
（`UserDefaults(suiteName:)`）与文件（Rime 用户目录 `RimeData/`、快捷短语
`shortcuts.json`、心跳 `heartbeat.json`）。

**自签安装时，App Group 需要签名用的证书描述文件包含该 group，否则共享容器
不可用。** ad-hoc 签名（`codesign -f -s -`）不带 entitlements，装上后：

- 设置改动只存在各进程自己的 `UserDefaults.standard` 里，主 App 改的键盘读不到；
- 启用向导读不到 `heartbeat.json`，永远显示「尚未添加键盘」；
- Rime 用户目录同步失效：扩展改用沙盒内 `Application Support/RimeUser`
  做 user 目录、读 appex 内 RimeData 做 shared 目录，键盘不崩，
  只丢学习持久化。

代码里已做退回处理：拿不到 suite 时用 `UserDefaults.standard`，读不到心跳文件
时显示「尚未添加键盘」，拿不到共享容器时用沙盒内 user 目录。**要让共享容器
真正工作，签名时必须用包含该 App Group 的描述文件**（Apple Developer 账号里建
App Group 并勾进描述文件），或改用 ESign 注入带 group 的描述文件重签。正式上架前
也要在 App Store Connect 里配好同一个 group。

## 第一版包含什么 / 不包含什么

包含（0.3.0）：

- 全拼输入：librime + 雾凇拼音 rime-ice（187.4 万词），模糊音 7 组默认规则、
  简拼、候选排序与自学习由 Rime 方案层负责
- 26 键键盘（原生布局 + 液态玻璃）、候选栏、退格/空格/回车/123/表情、
  数字符号页（含隔音符 `'` 键）、按键预览与震动
- 主 App：启用向导（添加键盘、完全访问状态、麦克风）、输入设置
  （模糊音、简拼、候选数、按键音/震动、自学习开关、清除学习数据、
  液态玻璃/深色/浅色主题）、用户词库管理（查看、删除、新增自造词，
  进 custom_phrase.txt）、快捷短语、备份导出/恢复、关于、常见问题
- Swift 层本地增强：快捷短语、日期时间候选、表情联想、邻键纠错
  （scratch session）、长按候选删词

不包含（第二阶段）：

- 语音输入（键盘藏浏览器采音 + 苹果端侧识别；主 App 里已留语音设置页占位，
  可提前授权麦克风备用）
- 双拼、五笔、手写、九宫格等其他输入方式
- 联想（上屏后预测下一个词）、长按符号
- 简繁输出开关（Rime 自带 traditionalization，不在本版 UI 里）
- 用户词库导入/导出、词典增量更新

## 本地开发注意

本地没有 Mac/Swift 工具链，**不能在本地编译验证**；每次改完都走 Codemagic 编，
编完下 IPA 验（显示名、包名、RimeData 在不在、能不能装）。
Rime 数据部署可以在本地先用 Homebrew 的 librime 1.18.0 自带 `rime_deployer`
跑通（实验构建 rime-data-build #1 就是这么验证的），保证 Codemagic 上不翻车。

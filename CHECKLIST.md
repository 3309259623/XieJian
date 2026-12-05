# 写简 0.3.0 自查清单（CHECKLIST）

> **前提：本地没有 Mac / Swift 工具链，一行 Swift 都没编译过。**
> 自查方式：逐文件通读 + pbxproj 结构校验脚本（见 §4）+
> 全部 plist / YAML / JSON 解析校验。
> **0.3.0 还没在 Codemagic 上编过**（构建 #11 是旧引擎的最后一编，
> 随引擎废弃而作废），第一版能不能用，以 Codemagic 上第一次 0.3.0
> 构建为准——§5 列了上机必查项。

## 1. 工程结构与构建

- 工程：`XieJian.xcodeproj`（`project.pbxproj` 770 行，81 个对象，scheme `XieJian`）。
由 `Tools/gen-project.py` 从文件清单生成（ID 由对象键算出，可重复生成，
生成时校验每个引用文件都在磁盘上）；以后在 Xcode 里改工程不用再跑它。
- 两个 target：主 App `XieJian`（Bundle ID `dev.xiejian.app.XieJian`）+
键盘扩展 `XieJianKeyboard`（`dev.xiejian.app.XieJian.Keyboard`，产物
`XieJianKeyboard.appex`，由主 App 的 "Embed App Extensions" 阶段嵌进
`PlugIns/`，带 `CodeSignOnCopy`）。librime 静态库（XCFramework）只链键盘
扩展；`RimeData` 文件夹引用进键盘扩展的 Resources 阶段。
- 部署目标 iOS 16.0，`SWIFT_VERSION = 5.0`，
版本 0.3.0（build 1），App Group `group.dev.xiejian.app.XieJian`。
- **自研引擎已废弃**：`Engine/` 7 个 `.swift` 文件 + `Engine/Tests/` 不再编进
任何 target（pbxproj 里已删引用，grep 验证 0 处引用），文件留磁盘，待以后
从 GitHub 网页端删除；`Engine/Package.swift` 仍留在磁盘上，但 `swift test`
不再是构建步骤。构建 #11 的邻键纠错测试失败（23 个过了 22 个）随引擎废弃
而作废，不修。
- Codemagic（`codemagic.yaml`，workflow `xiejian-unsigned-ipa`，手动触发）：
① 下载 librime 预编译静态库（ghostflyby 1.18.0-pack.0.0.0，解压到 `Vendor/`，
不进仓库）→ ② 下载 rime-ice 2026.06.30（`full.zip`）+ 打补丁（10 行模糊音
derive、`page_size` 5→10、写 `rime-ice.version`）→ ③ `rime_deployer` 部署，
生成 `RimeData/build/` → ④ `xcodebuild archive CODE_SIGNING_ALLOWED=NO` →
⑤ ad-hoc 签名 → ⑥ 校验显示名 + appex 里有 `RimeData/` → ⑦ 打 IPA。
产物：`XieJian-unsigned.ipa`、`XieJian.xcarchive.tgz`。

## 2. 文件清单（作用 + 关键 API 的 iOS 版本要求）

### 主 App（SwiftUI，target `XieJian`）

| 文件 | 行数 | 作用 | 关键 API（iOS 版本） |
|---|---|---|---|
| `App/XieJianApp.swift` | 14 | `@main` 入口，持有 `SettingsStore` 注入环境 | SwiftUI `App`（iOS 14+） |
| `App/Models/SettingsStore.swift` | 269 | 与扩展共用的设置：App Group `UserDefaults(suiteName:)`，拿不到退回 `.standard`；0.2.0 新增 13 个设置键（震动样式/强度、候选字号、按键预览、表情键、常驻标点、双空格句号、括号自动闭合、首排上滑数字、长按空格移光标、退格左滑震动、邻键纠错、日期候选、表情联想；主题默认 "glass"，hapticStyle 从旧 hapticsEnabled 一次性迁移）；`FileManager.xieJianSharedContainer`；静态 helper `keyboardStatus()` / `userWordCount()` / `shortcutCount()`（体验台、手感设置、词库数据共用，读 heartbeat.json / RimeData/custom_phrase.txt / shortcuts.json） | `UserDefaults(suiteName:)`（iOS 8+）、`containerURL(forSecurityApplicationGroupIdentifier:)`（iOS 8+） |
| `App/Views/ContentView.swift` | 146 | 首页：`NavigationStack` + 底部液态玻璃 Tab 栏（`ultraThinMaterial` 胶囊，选中项灰底药丸），4 个 Tab：体验台 / 手感设置 / 词库数据 / 隐私与安全；推入子页时 Tab 栏隐藏、底部留白取消；内含 `Theme`（#000000/#1C1C1E/#0A84FF）、`Card`（圆角 16pt）、`MenuRow` | `NavigationStack`（iOS 16+）、`.preferredColorScheme`（iOS 14+） |
| `App/Views/ExperienceView.swift` | 261 | 体验台（照 Lokey 体验台，固定浅色页）：深色 Hero 卡（画的圆角方块图标 + “简”字，无图片资源）+ 全拼 / v0.3.0 徽章 + 启用状态（读 heartbeat.json，[去启用]/[查看状态] 跳向导）；3 格数据（基础词库 187.4 万词 / 首选命中 就绪 / 自学习 N 条）；实时试打台（真实 TextField 唤起键盘）；快捷手势卡（4 格：长按空格移光标 / 左滑一键清空 / 长按候选删词 / 首排上滑输数字） | SwiftUI（iOS 16+） |
| `App/Views/SetupWizardView.swift` | 222 | 三步向导：读共享容器 `heartbeat.json` 判定添加/完全访问（lastSeen 超 7 天显示“较久未使用”）；打开系统设置；麦克风权限行 | `AVCaptureDevice.authorizationStatus(for:.audio)` / `requestAccess(for:)`（iOS 7+，iOS 16 可用；`AVAudioApplication` 是 iOS 17+ 才有的，**不能用**）、`UIApplication.openSettingsURLString`（iOS 16+ 的 Swift 写法）、`Text(date, style:.relative)`（iOS 15+） |
| `App/Views/SettingsView.swift` | 297 | 手感设置（0.2.0 照 Lokey 手感设置重做）：完全访问状态卡；触感与声音（震动样式分段 关闭/轻柔/清脆 + 强度滑条 %、退格左滑清空震动确认、按键音效）；输入方案与文字（全拼 26 键静态行、模糊音分组开关）；外观与键位布局（候选字号三档、按键字符预览、左下角表情键、空格左侧常驻标点）；盲打纠错与快捷手势（邻键纠错、首排上滑数字、长按空格移光标）；智能输入与候选增强（双空格句号、括号自动闭合、日期时间候选、表情旗帜联想）；输入（简拼、候选词数量）；自学习 + 清除学习数据（删 custom_phrase.txt 里 `# 写简用户词` 标记之后的用户词）；主题（液态玻璃/深色/浅色） | `confirmationDialog`（iOS 15+）、`.onChange(of:)` 单参闭包（iOS 16 形式，Xcode 16/17 SDK 下报 deprecation 警告，不报错，见 §6） |
| `App/Views/VoiceSettingsView.swift` | 60 | 第二阶段占位页：明确写“语音输入第二阶段推出”，开关禁用，说明藏浏览器采音 + 苹果端侧识别 | 同上 |
| `App/Views/UserWordsView.swift` | 772 | 词库数据（0.2.0 照 Lokey 词库数据页重做，无 Pro 付费墙、无 21 天衰减）：同步状态卡（读 heartbeat.json）；基础词库与扩展包（内置 rime-ice 2026.06.30，187.4 万词，build/ 约 41 MB，随 appex 下发）+ 词典信息子页；个人词库与快捷短语（本地常用与自造词库子页 = 原词库页内容，进 `RimeData/custom_phrase.txt`、自定义快捷短语子页 `shortcuts.json` 增删改）；无损备份与迁移子页（custom_phrase.txt 全文 + shortcuts.json 写临时文件 + ShareLink 导出、fileImporter 恢复并按词条合并） | `JSONSerialization`、`onDelete`（iOS 13+）、`ShareLink`（iOS 16+）、`.fileImporter`（iOS 14+）、`FileDocument`（iOS 14+） |
| `App/Views/PrivacyView.swift` | 111 | 隐私与安全（0.2.0 照 Lokey 隐私与安全页重做，原 AboutView）：版本 0.3.0、GitHub 公开仓库 Link（Safari 打开，0 网络框架与 0 Socket 符号是 0.2.0 的源码实测结论，0.3.0 随 Rime 接入要复查，见 §3-31）、引擎技术规格（librime 1.18.0 / rime-ice 2026.06.30 / 187.4 万词 / build/ 约 41 MB / 敏感词过滤 0 / Rime 排序 + 自学习 / 邻键纠错）、开源引擎与词库致谢（librime BSD-3-Clause、rime-ice GPL-3.0、OpenCC Apache-2.0）、署名说明、隐私声明、更多（语音输入、常见问题） | `LabeledContent`（iOS 16+）、`Link`（iOS 14+） |
| `App/Views/FAQView.swift` | 50 | 6 条 FAQ（键盘不出现、完全访问、语音、候选词不准、清除学习数据、切回系统键盘） | `DisclosureGroup`（iOS 14+） |
| `App/Info.plist` | — | 显示名“写简”、0.3.0/build 1、麦克风 + 语音识别用途说明、竖屏为主、仅 arm64 | `$(EXECUTABLE_NAME)` / `$(PRODUCT_BUNDLE_IDENTIFIER)` 占位 |
| `App/XieJian.entitlements` | — | App Group `group.dev.xiejian.app.XieJian` | 键名 `com.apple.security.application-groups` |
| `App/Assets.xcassets/` | — | `AppIcon`（18 个槽位全指同一张 1024 图，见 §6）、`AccentColor` #0A84FF | — |

### 键盘扩展（UIKit，target `XieJianKeyboard`）

| 文件 | 行数 | 作用 | 关键 API（iOS 版本） |
|---|---|---|---|
| `Keyboard/KeyboardViewController.swift` | 881 | 扩展入口（`UIInputViewController` 子类）：引擎初始化（`RimeEngine`：首次启动拷 RimeData 到共享容器，容器不可用时降级到沙盒内 `Application Support/RimeUser`）、每次出现重读设置 + `engine?.reloadUserData()`、buffer 与候选管理、**拼音以 marked text 显示在输入框里**（`setMarkedText` + bufferCursor 插入点）、空格/退格长按/回车/⇧/123/表情、按键音+震动（样式 关闭/轻柔/清脆 + 强度）、心跳 `heartbeat.json`、展开候选列表（`UITableView`，字号跟候选字号）、`didReceiveMemoryWarning` 清候选缓存、引擎失败降级为纯字母直输；0.2.0 新增：双空格句号、括号自动闭合、首排上滑数字、长按空格移光标（buffer 内移 bufferCursor，buffer 空时移正文光标）、退格左滑清空、长按候选删个人词、下拉展开、长按 ∨ 收键盘；`needsInputModeSwitchKey` 0.2.0 起不再重写（系统 Dock 提供切换，见 §3-22） | `UIInputViewController`（iOS 8+）、`hasFullAccess`（iOS 8+）、`setMarkedText(_:selectedRange:)`（iOS 8+）、`AudioServicesPlaySystemSound(1104)`（AudioToolbox）、`UIImpactFeedbackGenerator`（iOS 10+）、`Timer` + `RunLoop.main` `.common` modes（退格长按，见 §3）、`textDocumentProxy.documentContextBeforeInput` |
| `Keyboard/Views/KeyboardView.swift` | 613 | 键盘本体（0.2.0 照原生布局重做）：候选栏（40pt）+ 3 行字母（退格在第 3 行 1.5×）+ 底行（123 / 可选 😀 / 可选常驻标点 / 空格带右下角小“拼”字 / ⏎ 1.8×）；**没有第 5 条**（系统 Dock 自带地球仪/麦克风）；液态玻璃背景（iOS 26+ `UIGlassEffect`，低版本回退 `UIBlurEffect.systemMaterial`）；⇧ 三态循环、发送键文案按 `returnKeyType` 自适应、20 个表情悬浮面板、`showSymbols` 切换字母/符号页；首排上滑数字手势、退格左滑手势、空格长按 + 横滑手势；`fillBottomRow()` 按开关重填底行（空格宽 4× ±1）；启动时 `setShiftState(.lower)`（默认小写，见 §3-22） | `UIStackView`、手势/触摸事件（`.touchDown` / `.touchUpInside` / `.touchUpOutside` / `.touchCancel` / `.touchDragExit`）、`UIGlassEffect`（iOS 26+，`#available` 守卫，见 §3-23） |
| `Keyboard/Views/KeyButton.swift` | 269 | 按键 + `KeyboardTheme`（深色/浅色全部色值按给定值写死，圆角 6pt；0.2.0 新增 `.glass`：动态半透明色，浅色白 α0.60 / 深色白 α0.20）；按下变亮 + 上方放大预览由 `isHighlighted` 驱动 | `UIButton`、`CALayer.cornerRadius`（`clipsToBounds=false` 让预览溢出，圆角靠 layer 自身背景裁剪） |
| `Keyboard/Views/CandidateBarView.swift` | 208 | 候选栏（0.2.0 起只排候选词，不再显示拼音小字——拼音走 marked text）：N 个候选词（个数由控制器按 `candidateBarCount` 传，默认 8）、右侧 ∨/∧ 展开按钮；字号三档（标准 17 / 大 19 / 特大 21，`setCandidateFontSize`）；长按候选删词、下拉展开、长按 ∨ 收键盘（三个 delegate 方法）；降级提示态 | `UIButton.contentEdgeInsets`（iOS 15 起废弃但仍可用，报 deprecation 警告，不影响编译）、`UILongPressGestureRecognizer` / `UISwipeGestureRecognizer`（iOS 3.2+） |
| `Keyboard/Views/SymbolsView.swift` | 161 | 数字符号页：1–0；，。？！；：""''；（）《》@#%*；`'` 隔音符在第 3 行（见 §3-2）；底行 ABC、+-/=_$&、⌫（ABC/⌫ 各 1.5 倍宽）；`setPreviewsEnabled`（符号键预览开关，见 §3-24） | 同 KeyButton |
| `Keyboard/Info.plist` | — | `com.apple.keyboard-service`、`RequestsOpenAccess=true`（见 §3-3）、`PrimaryLanguage zh-Hans`、显示名“写简”、Bundle ID `dev.xiejian.app.XieJian.Keyboard`、部署目标 iOS 16.0、`NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).KeyboardViewController` | `CFBundleExecutable` 用 `$(EXECUTABLE_NAME)`（见 §3-5） |
| `Keyboard/Keyboard.entitlements` | — | App Group | 键名 `com.apple.security.application-groups`（见 §3-4） |

### Rime 桥接（只编进键盘扩展 target，`Keyboard/Rime/`）

| 文件 | 行数 | 作用 | 关键点 |
|---|---|---|---|
| `Keyboard/Rime/RimeBridge.h` | 104 | C 桥接头文件：扁平 C 函数声明（Initialize / CreateSession / DestroySession / ProcessKey / CommitComposition / ClearComposition / SelectCandidate / DeleteCandidate / SetOption / SelectSchema / CurrentSchemaIs / SyncUserData / SetInput / RefreshContext / CandidateCount / CandidateText / CandidateComment / GetCommitText / SetCaretPos…）；`SWIFT_OBJC_BRIDGING_HEADER` 指向它（只在键盘 target 的构建设置里） | 纯 C，包 `rime_api.h` |
| `Keyboard/Rime/RimeBridge.c` | 329 | C 桥接实现：包 `rime_api.h` 的函数指针结构体，内部静态快照存当前 session 的上下文（候选列表、提交文本）；Swift 层只读快照，不直接碰 Rime 的 C 结构 | 只编进键盘 target |
| `Keyboard/Rime/RimeEngine.swift` | 587 | Swift 引擎层：数据准备与拷贝（首次启动拷 RimeData 到共享容器、容器不可用时降级到沙盒内 `Application Support/RimeUser`）、候选组装（Rime 候选 + Swift 层命中项：shortcuts.json、custom_phrase.txt、日期、表情）、`applySettings` / `setFuzzy` / `reloadUserData` / `deleteCandidate` / `syncUserData`、邻键纠错 scratch session | 只编进键盘 target |

### 构建机现场生成（不进仓库）

| 文件 | 作用 |
|---|---|
| `Vendor/librime-static.xcframework/` | ghostflyby 预编译 librime 1.18.0 静态库（1.18.0-pack.0.0.0，18.6 MB，已静态合并 librime-lua/octagram/predict，iOS 真机 arm64 切片）；构建机下载解压，只链键盘 target（主 App 的 Frameworks 阶段为空） |
| `RimeData/` | rime-ice 2026.06.30 源码 + 构建机 `rime_deployer` 预编的 `build/`（14 个 `.table.bin`/`.prism.bin`，约 41 MB）+ `rime-ice.version`（一行 `2026.06.30`）；文件夹引用进键盘扩展 Resources，随 appex 下发；构建机现场生成，不进仓库 |

### 自研引擎（已废弃，不再编进任何 target）

`Engine/Sources/XieJianEngine/` 7 个文件（Syllables / Settings / Dictionary / Fuzzy / Segmentation / UserLearning / PinyinEngine）+ `Engine/Tests/XieJianEngineTests/EngineTests.swift` + `Engine/Package.swift` + `Engine/Sources/XieJianEngine/DictionaryFormat.md`：pbxproj 里已删全部引用，文件留磁盘，待以后从 GitHub 网页端删除。旧引擎的 26 项 Python 模拟断言与 23 个单元测试随之作废（见 §4）。

### 工具与数据

| 文件 | 作用 |
|---|---|
| `Tools/build-dict.py`（452 行） | 已废弃：CC-CEDICT 词典编译脚本（0.3.0 不再构建；文件留磁盘） |
| `Tools/gen-project.py`（605 行） | 生成 `XieJian.xcodeproj` 的脚手架脚本（见 §1） |
| `Data/cedict_1_0_ts_utf-8_mdbg.txt.gz` | 已废弃：CC-CEDICT 原文（CC BY-SA 4.0，3,989,266 字节），0.3.0 不再用 |
| `Data/wordfreq_zh.txt` | 已废弃：wordfreq 中文词频（CC BY-SA 4.0，8,133,162 字节，334,609 条），0.3.0 不再用 |
| `Data/custom-words.txt` | 已废弃：人工加词（0.3.0 自造词改走 `RimeData/custom_phrase.txt`） |
| `Data/LICENSES/CC-BY-SA-4.0.txt` | 已废弃：旧词典原料的许可证全文（0.3.0 的许可证见 §3-30：librime BSD-3-Clause、rime-ice GPL-3.0） |
| `codemagic.yaml` | 构建配置（见 §1），6 个脚本步骤 + 2 个产物 |
| `README.md` | 项目说明、目录结构、词典编译、Codemagic 流程、App Group 自签风险、包含/不包含清单 |

## 3. 集成时修掉的问题（自查中发现并已修）

1. **`Keyboard/Views/SymbolsView.swift` 7 处 `=.` 是编译错误**：`theme: KeyboardTheme =.dark`、
`mainStack.axis =.vertical` 等。Swift 词法里 `=.` 会被当成一个运算符
（`=.` + `dark` 解析失败），必须写成 `=.dark`。已全部改掉；全项目
扫过一遍，没有其他运算符+`.` 连写的隐患（`?.` 可选链是合法的）。
2. **隔音符 `'` 原来敲不出来**：字母页没有 `'` 键，符号页第 3 行留了个空字符串
的死键。已把空键换成 `'`，并在 `KeyboardViewController` 里加了
`handleApostrophe()`：有输入串时 `'` 进 buffer（引擎按 `'` 切分，如
`xi'an`）；空串时直接上屏一个 `'`；连续两个 `'` 忽略。`'` 不走
“先上屏候选再插符号”的路（否则永远打不出 `xi'an`）。
3. **`Keyboard/Info.plist` 的 `RequestsOpenAccess` 原来是 `false`**：`false`
时系统根本不显示“允许完全访问”开关，用户永远开不了，启用向导第 2 步
成死路，自学习/用户词库同步/语音全不可用。DESIGN §3.3 要求引导用户
打开它，已改成 `true`。没开时代码仍按默认值退回（见 §6）。
4. **`Keyboard/Keyboard.entitlements` 的键名原来是 `application-groups`**：
扩展的 App Group entitlement 键名必须是
`com.apple.security.application-groups`，写错等于没声明，扩展永远拿不到
共享容器。已改；主 App 那份本来就是对的。
5. **`Keyboard/Info.plist` 的 `CFBundleExecutable` 原来硬编码 `Keyboard`**：
与产物名 `XieJianKeyboard` 对不上，扩展加载会失败。已改成
`$(EXECUTABLE_NAME)`（与主 App 的写法一致）。
6. **`user-learning.json` 的 `lastUsed` 原来是数字时间戳**：引擎用
`TimeInterval` 写，主 App 用 ISO8601 字符串读——主 App 一改写，引擎
再读就解码失败，学习数据整份丢失。已统一成 ISO8601 字符串（UTC，带毫秒），
与主 App 的 `ISO8601Date.string` 一致；`EngineTests` 里有写→读→再加载的
回归测试。
7. **用户词（自造词）原来查不出来**：引擎只拿学过的词给词典词加分，主 App 里
新增的自造词如果不在 CC-CEDICT 里，永远不会出现在候选里（DESIGN §4
要求用户词进候选）。已加 `UserLearning.words(for:)` + 引擎的用户词候选
路径（按音节精确匹配，基准分 −3.0，再叠加长度加权与自学习加分）。
8. **`learnEnabled` 关了仍在排序里用学习加分**：`commit()` 本来就按开关门控
记录，但 `candidates(for:)` 里的加分没门控，关了自学习之前学的数据还在
影响排序。已把学习加分与二元组加分都按 `settings.learnEnabled` 门控；
主 App 里新增的自造词不受此限（它是用户明确加的，不是学出来的）。
9. **候选栏数量与引擎上限共用 `maxCandidates` 键**：设置页的 5/8/10 一改就把
引擎的返回上限（默认 50，展开列表用）改成 5/8/10，展开列表被截断。已拆成
独立键 `candidateBarCount`（默认 8，管候选栏一次显示几个），`maxCandidates`
保持 50 不动，设置页不暴露。
10. **切分 beam 会丢长输入的自然切法**：分数只看音节数时，同轮次、同音节数的
切法全同分，生成顺序靠后的正确切法会被 beam 宽截掉——实测
`xiejianshurufa` 的 `[xie, jian, shu, ru, fa]` 在旧分数下出不来。
已在分数里加覆盖项 `+0.01 × 已覆盖字母数`（同音节数时偏向长音节）；
10 个长串压力测试全过。
11. **带不完整末音节的切分会查部分序列**：`xi'an` 的 `[xi] + 尾巴 "an"` 会把
系/西（单字，词频高）排到西安前面。已改成：带尾巴的切分只做尾巴展开，
不查部分序列；完整切分才查精确匹配。
12. **测试里 `await` 写在 `XCTAssert(...)` 里编译不过**（2026-12-06 Codemagic
首次构建 #1，Xcode 27.2，`Engine unit tests` 步骤失败）：`XCTAssertTrue(await
engine.candidates(for: "").isEmpty)` 等 4 处——`await` 不能出现在 autoclosure
参数里。已把 `await` 全部提到断言外面（先 `let x = await ...` 再断言 `x`）。
同文件其他断言本来就是先取值再断言，不受影响。
13. **词典读取用 `load(as:)` 在未对齐地址上崩溃**（2026-12-06 Codemagic
构建 #2，`Engine unit tests`，`testApostropheSeparator` 首个用例触发
`Fatal error: load from misaligned raw pointer`）：音节表变长，序列索引
起始偏移实测是 1801（1 mod 4），词条区、偏移表也都是 1 mod 4，所以
序列记录里的 u16/u32、词条里的 f32 全部未对齐，ARM64 上 `load(as:)`
直接 trap。已把 `Dictionary.swift` 里 7 处 `load` 全改成
`loadUnaligned`；格式文档里补了读取端注意事项。词典文件本身没问题
（Python 按同一偏移读出 `xi'an` → 西安、锡安，与预期一致）。
14. **测试对 `Fuzzy.counterpart` 的预期与模块设计不一致**（2026-12-06
Codemagic 构建 #3，16 个测试 15 个过，唯一失败 `testFuzzyCounterpart`）：
测试断言 `counterpart(of: "ng", for: .nL)` 为 nil，理由是 "lg" 不是合法
音节；但 `Fuzzy.swift` 的设计是 counterpart 只做字面对换（返回 "lg"），
由 `variants` 按音节表过滤非法变体。已按设计改测试：断言 counterpart
返回 "lg"，并断言 `variants(of: "ng", ...)` 里不含 "lg"。实现没动。
15. **工程文件 `sourceTree = <group>;` 没加引号，Xcode 打不开工程**
（2026-12-06 Codemagic 构建 #4，`Archive` 步骤：`Unable to read project
'XieJian.xcodeproj' ... not a valid property list`）：OpenStep plist 里
`<group>` 不是合法裸字符串，必须写成 `"<group>"`。生成脚本
`Tools/gen-project.py` 的 `q()` 本来会给含特殊字符的值加引号，但
`fileref`/`group` 两处直接把 `"<group>"` 当裸值塞进去了，38 处全错。
已修脚本并重新生成 pbxproj（diff 只有这 38 行加引号），再用手写解析器
全量校验：零非法字符、2339 个 token 全部消费、rootObject 有效。
16. **引擎组路径写错，Xcode 找不到 7 个引擎源文件**（2026-12-06 Codemagic
构建 #5，`Archive`：`Build input files cannot be found:
'.../Engine/Dictionary.swift' ...`，只报了键盘目标，主 App 目标同样
会错）：生成脚本里引擎组 path 写的是 `"Engine"`，文件实际在
`Engine/Sources/XieJianEngine/`。已改成
`path="Engine/Sources/XieJianEngine"` 并重新生成；这次补了路径校验——
按 group path + fileRef path 逐个解析 31 个文件引用，29 个源码文件全在，
只剩 `XieJian.app` / `XieJianKeyboard.appex` 两个产物（构建前不存在，
正常）。
17. **键盘入口 `import XieJianEngine` 无法解析**（2026-12-06 Codemagic
构建 #6，`Archive`：`Unable to resolve module dependency: 'XieJianEngine'`）：
引擎 7 个文件是直接编进主 App 与键盘扩展两个 target 的（§1 的决策），
Xcode 工程里根本没有一个叫 XieJianEngine 的模块，`import` 无从解析。
已删掉 `KeyboardViewController.swift` 第 15 行的 import（同 target 内
引擎类型直接可见；全项目扫过，只有这一个文件在测试之外 import 了它，
测试文件的 `@testable import` 不动，那是 SwiftPM 测试 target 需要的）。
18. **`needsInputModeSwitchKey = false` 赋值编译不过**（2026-12-06 Codemagic
构建 #7，`Archive`：`cannot assign to property: 'needsInputModeSwitchKey'
is a get-only property`）：`UIInputViewController` 的这个属性是只读的，
只能重写 getter。已把 `viewDidLoad` 里的赋值改成类级别
`override var needsInputModeSwitchKey: Bool { false }`（自带 🌐 键的
意图不变）。
21. **全量静态排查（2026-12-06 05:09，构建 #10 进行中）**：工程文件、
两个 target 的 Sources/Resources/Embed phases、构建设置、scheme、
codemagic.yaml、两份 Info.plist、两份 entitlements、全部 import、
扩展禁用 API、只读属性赋值、重复类型名、iOS 17+ API、设置键与
App Group 字符串、图标文件、用户词文件格式——能静态查的都查了，
没发现新的编译问题。只剩两条无害警告：`contentEdgeInsets` 在
iOS 15 弃用（CandidateBarView:136）、键盘 Info.plist 里的
UIDeviceFamily 会被 Xcode 覆盖。本地没有 Swift/Xcode，只能静态查，
最终仍以构建机编译为准。
19. **`FuzzyGroup` 在主 App 目标里定义了两次**（2026-12-06 Codemagic
构建 #8，`Archive`：`'FuzzyGroup' is ambiguous for type lookup`）：
引擎 `Settings.swift` 里已有 `public enum FuzzyGroup`（9 组，hF/rL
也在内，`Fuzzy.swift` 有对应变体），主 App 的 `SettingsStore.swift`
又定义了一个同名枚举（只多了 `label` / `Identifiable`）；引擎文件
直接编进主 App target 后两者冲突。已删掉主 App 的重复定义，改成对
引擎枚举的 extension（只补 `label` + `Identifiable`）；全项目扫过，
两个 target 里这是唯一重复的顶层类型名（键盘 target 无重复）。
20. **扩展里的 `id` 缺 `public`**（2026-12-06 Codemagic 构建 #9，
`Archive`：`property 'id' must be declared public because it matches a
requirement in public protocol 'Identifiable'`）：`FuzzyGroup` 是引擎里
的 public 枚举，扩展里满足 public 协议要求的成员也得是 public。已改
成 `public var id: String { rawValue }`（`label` 不是协议要求，内部
访问即可，不动）。
22. **Beam 尾巴惩罚太轻，完整切分被不完整切分压住**（2026-12-06 0.2.0，
用户反馈 `xiejian` 首选错成 歹）：尾巴惩罚 −0.05，完整音节代价
−0.1 + 0.01×音节长，导致 `['xie'] + 尾巴 "jian"`（−0.12）排在完整
`['xie','jian']`（−0.13）前面。Python 对照真实 dict.bin 模拟证明：
按 shipped 代码 + 词典，`xiejian` 应出 [写简， 鞋匠， 蟹酱]，手机上
显示的 [歹， 鞋匠， 歇脚， 斜角， 蟹酱， 斜交] 无法从代码 + 词典复现
（歹 只在 [dai] 序列里出现一次，[xie,jiao] 的词与 jian 无模糊映射）——
原因未定，不能瞎猜。已做的：尾巴惩罚改成 −0.12（Segmentation.swift），
完整切分优先；加回归测试 testXieJianFirstCandidate /
testCompleteSegmentationRanksFirst；让用户在 0.2.0 上重测 `xiejian`
报首选，若 歹 再出现再加机上诊断。
23. **0.2.0 原生布局对齐（2026-12-06 用户截图反馈）**：0.1.0 的问题——
字母默认大写（init 没调 `setShiftState(.lower)`）、候选栏空闲时黑空
（原生有预测行）、退格在第 1 行、回车在第 2 行、第 3 行放 ，。？ 标
点键、底部第 5 条黑条（🌐/🎙）与 iOS 26 系统浅色 Dock 格格不入、
拼音只显示在候选栏小字里（原生用 marked text 显示在输入框里）。
0.2.0 已全改：退格第 3 行、回车底行、字母区无标点键、第 5 条删除、
`needsInputModeSwitchKey` 不再重写（系统 Dock 提供切换）、拼音走
`setMarkedText` + bufferCursor 插入点、启动调 `setShiftState(.lower)`。
24. **液态玻璃（2026-12-06 用户“我要液态玻璃”）**：键盘背景 iOS 26+
用 `UIGlassEffect`，低版本回退 `UIBlurEffect.systemMaterial`，`#available`
守卫；若构建 SDK 里没有 `UIGlassEffect` 符号，构建会失败，届时只留
blur 回退。主题 `.glass` 是默认；深色/浅色保留。
25. **0.2.0 主 App 照 Lokey 重做（2026-12-06 用户“按照这个项目做”+
“app 的 ui 做成这样”+“加入这些功能”）**：体验台（固定浅色页 + 深色
Hero 卡 + 3 格数据 + 实时试打台 + 快捷手势卡）、手感设置（震动样式/
强度、候选字号、按键预览、表情键、常驻标点、邻键纠错、首排上滑数字、
长按空格移光标、双空格句号、括号自动闭合、日期时间候选、表情联想）、
词库数据（同步状态卡、基础词库信息、个人词库、快捷短语、备份导出/
恢复合并）、隐私与安全（GitHub 公开仓库 Link、引擎技术规格；0 网络
框架与 0 Socket 符号是 App/Keyboard/Engine 源码 grep 实测结论）。
**没做的 Lokey 功能**（交付时如实说）：26 键滑行输入、九宫格/双拼、
盲打热区云图与热区自适应校准、Pro 付费墙、英文首字母自动大写、
单手键盘/横屏分拆、简繁输出、外部 .lokeypack 包导入、Rime 词库导入/同步。
26. **Rime 桥接 API 对齐**：`RimeBridge.h` 声明的函数与 `RimeBridge.c` 的实现、
`RimeEngine.swift` 的调用点逐个对上（函数名、参数、返回值）；C 侧内部静态
快照的字段（候选列表、提交文本）与 Swift 侧读的字段一致；
`SWIFT_OBJC_BRIDGING_HEADER = Keyboard/Rime/RimeBridge.h` 只在键盘 target
的构建设置里（两处配置都有）。
27. **schema 补丁 10 行**：构建机部署前，`rime_ice.schema.yaml` 的
speller/algebra 段取消注释 10 行模糊音 derive（zcs 平翘舌、l/n、an/ang、
en/eng、in/ing 五组），其余 derive 行（h/f、r/l、g/k、ian/iang、uan/uang、
ai/an、ong/un 等）保持注释不动；补丁用精确匹配行内容（内联 python3，
不用 sed，免特殊字符出错）。
28. **page_size 10**：`default.yaml` 里 `page_size: 5` 改成 `page_size: 10`；
部署后删原始 YAML 词典与用不上的方案文件。
29. **rime-ice.version**：`RimeData/rime-ice.version` 内容一行 `2026.06.30`；
扩展首次启动靠它判断共享容器里的拷贝是否过期，版本对不上重拷。
30. **GPL 声明**：仓库放 librime（BSD-3-Clause）与雾凇拼音 rime-ice（GPL-3.0）
许可证全文与致谢；App 内「关于」页写明引擎与词库来源（librime 1.18.0、
rime-ice 2026.06.30）与许可证；分发物（IPA）里含 GPL-3.0 的词库数据与
方案文件，保留原作者信息。
31. **零网络复查**：0.2.0 的“0 网络框架与 0 Socket 符号”是 App/Keyboard/
Engine 源码 grep 的结论；0.3.0 接入 librime 静态库与 RimeData 后要重新
grep（源码 + 链接的库符号），确认仍无网络调用，再更新隐私页的说法。
32. **构建 #11 的邻键纠错测试失败已作废**：23 个过了 22 个，失败在旧引擎的
邻键纠错测试；引擎已换 Rime，不修；邻键纠错现在是 Swift 层的 scratch
session 回退，真机验证（见 §5）。

## 4. 已验证的事

- **rime-data-build #1 成功**（2026-12-06 06:16，1 分 34 秒）：Homebrew
librime 1.18.0 自带 `rime_deployer`（不带 Lua）部署 rime-ice 2026.06.30
成功；build/ 共 14 个 `.table.bin`/`.prism.bin`（`rime_ice.table.bin` 最大），
build/ 约 41 MB，整包约 45 MB。
- **pbxproj 结构校验**（0.3.0，静态查过）：81 个对象（原 94 个）；
`MARKETING_VERSION = 0.3.0`（4 处）；两处 Info.plist 的
`CFBundleShortVersionString` 都是 0.3.0（build 1）；
`librime-static.xcframework` 只在键盘 target 的 Frameworks 阶段
（主 App 的 Frameworks 阶段为空）；`RimeData` 文件夹引用在键盘扩展的
Resources 阶段；`SWIFT_OBJC_BRIDGING_HEADER = Keyboard/Rime/RimeBridge.h`
在键盘 target 的两处配置里；Engine 文件与 `dict.bin` 在 pbxproj 里
0 处引用。
- **Rime 桥接静态检查结果**：`Keyboard/Rime/` 三个文件在磁盘上
（RimeBridge.h 104 行、RimeBridge.c 329 行、RimeEngine.swift 587 行）；
`RimeEngine.swift` 里的 `applySettings` / `setFuzzy` / `reloadUserData` /
`deleteCandidate` / `syncUserData` 与 `RimeBridge.h` 的声明逐项对得上；
`setFuzzy` 改写的 derive 行与构建机补丁的 10 行是同一组规则（zh/ch/sh
共用两条，见 §3-27）；`custom_phrase.txt` 的 `# 写简用户词` 标记、
`shortcuts.json` 在容器根目录的位置与代码一致。
- **引擎逻辑 Python 模拟**（0.2.0 自研引擎，已废弃，仅留记录）：`/tmp/simulate_engine.py`，
对照真实 `dict.bin` 逐行模拟引擎逻辑，**26 项断言全过**，包括：
查词首选（zhongguo→中国、nihao→你好、wo→我、de→的）、自造词（xiejian→写简）、
不完整尾巴（zhongg→中国）、隔音符（xi'an→西安）、模糊音（zongguo→中国）、
简拼（zg→中国）、空输入/非法输入、切分、模糊音对照、用户词查找、自学习开关门控。
另有 10 个长串切分压力测试（zhongguorenmin、shanghaishizhang、beijingdaxue 等）全过。
模拟还抓出过两个真 bug（上面 §3-10、§3-11），修完重跑全过。
- **词典构建脚本自带校验**（0.2.0，已废弃，仅留记录）：`python3 Tools/build-dict.py --verify` 6/6 通过。
- **0.2.0 尾巴惩罚修复的 Python 复核**（0.2.0 自研引擎，已废弃，仅留记录）：对照真实 `dict.bin` 重跑模拟，完整
切分 `['xie','jian']` 现排第一；`zhongg` 仍走尾巴路径；`xi'an` 首选
`[xi,an]`；长输入 `xiejianshurufa` 不受影响。新增的 7 个 Swift 单元测试
本地没跑过（无 Swift 工具链），随 Codemagic 构建 #11 一起跑。
- **格式校验**：2 个 plist、3 个 JSON、1 个 YAML 全部解析通过（本次改档时重验）。

## 5. 未验证的事（必须上 Codemagic 编一次）

全部 Swift 代码**都没编译过**，0.3.0 的 Rime 桥接与 Swift 引擎层也没编过。
最可能出问题的地方，按风险排序：

1. `project.pbxproj` 是手写的（脚本生成）：结构校验已过，但 Xcode 自己的校验
更严，第一次打开/构建最可能在这里翻车。
2. `librime-static.xcframework` 的链接：只链键盘 target，头文件搜索路径
`$(PROJECT_DIR)/Vendor/librime-static.xcframework/ios-arm64/Headers` 是否
指向构建机解压后的实际位置；`SWIFT_OBJC_BRIDGING_HEADER` 是否被 Xcode 接受。
3. `APPLICATION_EXTENSION_API_ONLY = YES` 下扩展 target 是否有非扩展安全 API：
重点是 `AudioServicesPlaySystemSound`、`Timer`、`UIImpactFeedbackGenerator`
——按文档都应是安全的，但要以构建为准。
4. Rime 初始化：`RimeBridgeInitialize` 的 shared_dir / user_dir 是否指向
真实存在的目录（appex 内 RimeData / 容器内 RimeData 拷贝），`rime_ice`
方案是否选得上。
5. `RimeData/` 是否进了 appex（codemagic 有校验步，漏了会按设计失败），
`build/` 里的 14 个 `.table.bin`/`.prism.bin` 是否齐全。
6. `NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).KeyboardViewController`
的解析、扩展能否加载、键盘能否弹出。
7. AppIcon 单张 1024 图覆盖全部 18 个槽位：Xcode 可能警告尺寸缺失，但应能编过；
正式上架前要拆成各尺寸。
8. `onChange(of:)` 单参、`contentEdgeInsets` 的 deprecation 警告（不影响编译）。

**首次上机必查（0.3.0）**：键盘能否弹出 → 打 `xiejian` 首选是不是写简 →
打 `zhongguo` 首选是不是中国 → 空格上屏 → 回车上屏不换行 → 符号页 `'` 隔音符
打 `xi'an` 出西安 → 退格长按连续删 → 设置页改候选数后候选栏数量跟着变 →
向导里“允许完全访问”开关出现且状态同步 → 主 App 改模糊音开关后键盘回来生效 →
自造词新增后能打出来（进 `RimeData/custom_phrase.txt`）。

**0.3.0 新增上机必查**：打 `xiejian` 首选应为写简（0.1.0 的异常：首选错成
歹，见 §3-22；0.3.0 换 Rime 后重测，若 歹 再出现再加机上诊断）→ 模糊音：
打 `zongguo`（z 代 zh）首选应为中国 → 日期：打 `rq` 出今天日期 →
自定义短语：新增简码后输入简码首位出短语 → 首次启动拷贝：装好后首次切到
键盘，共享容器里出现 RimeData 且 `rime-ice.version` 为 `2026.06.30` →
容器不可用降级：自签无 entitlements 时键盘仍能弹出打字（学习不持久化）→
候选数 5/8/10：设置页改后候选栏数量跟着变，展开列表不受影响 →
长按候选删自造词：长按 Rime 候选删词后，再打同一拼音不再出现该词。

**0.2.0 已验过的上机项（0.3.0 回归时顺带复查）**：键盘默认小写 → 拼音以
marked text 显示在输入框里（不是候选栏小字）→ 退格在第 3 行、回车在底行、
字母区无标点键、无第 5 条黑条（系统 Dock 的地球仪/麦克风正常出现）→
液态玻璃效果（iOS 26+）→ 体验台 4 个 Tab 切换、Hero 卡状态、试打台唤起键盘 →
手感设置各开关改后键盘即时生效（震动样式/强度、候选字号、按键预览、表情键显隐、
常驻标点、邻键纠错 `zhonggup` → 中国、首排上滑数字、长按空格移光标、双空格句号、
括号自动闭合、日期候选 `riqi`、表情联想 `haha` → 😂）→ 快捷短语新增后
输入简码首位出短语 → 长按候选栏个人词删除 → 备份导出/恢复合并 →
隐私与安全页 GitHub 链接在 Safari 打开。

## 6. 已知风险与取舍

- **App Group 自签风险**（README 已写）：ad-hoc 签名不带 entitlements，装上后
共享容器不可用，设置/心跳/Rime 用户目录同步全部失效，代码里已做退回处理（默认
值 + 沙盒内 `Application Support/RimeUser` + 内存内学习）；要让共享容器真正工作，签名时必须用包含该 App Group 的
描述文件。
- **setFuzzy 待真机验证**：改写 user 目录 schema 的办法依赖 Rime 实时读 schema；
若真机上改动不生效，模糊音以出厂编入的 7 组默认规则为准（见 DESIGN §4.6-1）。
- **zh/ch/sh 模糊音不可单独开关**：三组在 Rime 里共用两条 derive 规则，
任一开即三组全开（出厂默认就是全开）。
- **词典加载失败降级为纯字母直输**：Rime 初始化失败时候选栏显示提示，
键盘仍能弹出（不在启动时崩）。
- **键盘高度写死竖屏 302pt、横屏 246pt**，未按不同机型微调。
- **符号页 ⌫ 只有单次删除**，没有长按连续删（字母页有）。
- **表情只有 20 个固定表情**，无最近使用。
- **`UserWordsView` 新增自造词不校验音节是否合法**：非法音节的词永远查不出来，
只占一条记录（v1 接受，第二阶段加校验）。
- **`maxCandidates` 默认 50，设置页不暴露**：只有 `candidateBarCount` 5/8/10
可调；展开列表上限固定 50。
- **IPA 约 50–70 MB**（0.3.0）：build/ 约 41 MB + librime 静态库 + 其余文件；
ESign 下载与安装时间变长。
- **Codemagic 免费额度 500 macOS M2 分钟/月**，构建失败重试也计费。
- **单张 1024 图做图标**：仅适合自签安装，正式上架前要拆成各尺寸。

## 7. 第二阶段接口（已留好，不用改结构）

- **键盘**：`KeyboardViewController.dictationHandler: (() -> Void)?`——第一版
为 `nil`，点 🎙 只弹提示“语音输入第二阶段推出”；第二阶段把真正的语音
启动闭包赋到这里，麦克风图标随 `setMicrophoneEnabled` 恢复正常颜色。
麦克风键位在底行右下角，`setMicrophoneEnabled(false)` 第一版写死灰色。
- **主 App**：`VoiceSettingsView` 占位页（开关禁用，说明方案）、`voiceEnabled`
开关（已存设置键，禁用状态）、麦克风权限页（可提前授权备用）。
- **语音方案**：按 DESIGN §7（隐藏 WKWebView + 原生识别；注意任务里说的
“第 8 节”是笔误，文档里语音是 §7、构建/发布是 §8）。
`AnalyzerInputConverter` 的版本可用性要在构建 SDK 里重新核实。
- **双拼/五笔不在本版 scope**：Rime 方案层以后再接，不动桥接。
- **联想/纠错、长按符号、用户词导入导出、词典热更新**：第二阶段，都不在 v1 里。

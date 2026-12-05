#!/usr/bin/env python3
"""生成 XieJian.xcodeproj（project.pbxproj + XieJian.xcscheme）。

背景：本地没有 Mac/Xcode，工程文件只能手写。直接手写 500 行 pbxproj 容易
把 24 位对象 ID 的交叉引用写错，所以用这个脚本从文件清单生成：ID 由对象
的稳定键算出来（md5 前 24 位），同一份清单每次生成的结果完全一致；
生成时逐个校验引用的文件都在磁盘上。

用法：
    python3 Tools/gen-project.py
    # 输出：XieJian.xcodeproj/project.pbxproj
    #       XieJian.xcodeproj/xcshareddata/xcschemes/XieJian.xcscheme

改动说明：
- 旧自研引擎已废弃（0.3.0 起用 librime），Engine 文件保留在磁盘上但不再编进
  任何 target。Package.swift 仍保留，供 `swift test` 用。
- librime 静态 XCFramework 与 RimeData（预编译词典数据）由 Codemagic 构建机
  现场生成，本地允许缺失（OPTIONAL_PATHS）；其余文件缺失仍报错退出。
- 以后在 Xcode 里加文件，Xcode 会自己改 pbxproj；这个脚本只是首次脚手架，
  不必每次都跑。
"""

import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
XCODEPROJ = os.path.join(ROOT, "XieJian.xcodeproj")
SCHEMES_DIR = os.path.join(XCODEPROJ, "xcshareddata", "xcschemes")

# ---------------------------------------------------------------- 文件清单
APP_SWIFT = [
    "App/XieJianApp.swift",
    "App/Models/SettingsStore.swift",
    "App/Views/ContentView.swift",
    "App/Views/ExperienceView.swift",
    "App/Views/SetupWizardView.swift",
    "App/Views/SettingsView.swift",
    "App/Views/VoiceSettingsView.swift",
    "App/Views/UserWordsView.swift",
    "App/Views/PrivacyView.swift",
    "App/Views/FAQView.swift",
]
# 旧自研引擎已废弃（0.3.0 起用 librime），Engine 文件保留在磁盘上但不再编进任何 target。
RIME_FILES = [
    "Keyboard/Rime/RimeBridge.c",
    "Keyboard/Rime/RimeBridge.h",
    "Keyboard/Rime/RimeEngine.swift",
]
# 由 Codemagic 构建机现场生成，本地允许缺失，不进 check_exists 的必查清单。
OPTIONAL_PATHS = {"Vendor/librime-static.xcframework", "RimeData"}
KEYBOARD_SWIFT = [
    "Keyboard/KeyboardViewController.swift",
    "Keyboard/Views/CandidateBarView.swift",
    "Keyboard/Views/KeyButton.swift",
    "Keyboard/Views/KeyboardView.swift",
    "Keyboard/Views/SymbolsView.swift",
]
APP_FILES = [  # 非源码文件（进工程导航，不进编译）
    "App/Info.plist",
    "App/XieJian.entitlements",
    "App/Assets.xcassets",
]
KEYBOARD_FILES = [
    "Keyboard/Info.plist",
    "Keyboard/Keyboard.entitlements",
]
TOP_FILES = ["README.md", "CHECKLIST.md", "codemagic.yaml"]


def check_exists(paths):
    missing = [p for p in paths if not os.path.exists(os.path.join(ROOT, p))]
    if missing:
        print("缺失文件（先补齐再生成）：", file=sys.stderr)
        for p in missing:
            print("  " + p, file=sys.stderr)
        sys.exit(1)


# ---------------------------------------------------------------- ID 生成
def oid(key):
    """由稳定键算 24 位大写 hex ID。"""
    return hashlib.md5(key.encode("utf-8")).hexdigest()[:24].upper()


# ---------------------------------------------------------------- plist 写法
def q(s):
    """pbxproj 里字符串需不需要引号：含空格或特殊字符时加引号。"""
    import re
    if re.fullmatch(r"[A-Za-z0-9_./$-]+", s):
        return s
    return '"%s"' % s.replace('"', '\\"')


def lst(items, indent):
    """plist 数组（多行写法）。"""
    pad = "\t" * indent
    if not items:
        return "( )"
    lines = ["("]
    for item in items:
        lines.append(pad + "\t" + item + ",")
    lines.append(pad + ")")
    return "\n".join(lines)


class Obj:
    """一个 pbxproj 对象：id、注释、isa、字段（有序）。"""

    def __init__(self, key, comment, isa):
        self.id = oid(key)
        self.comment = comment
        self.isa = isa
        self.fields = []  # (name, value-string) 已排版好

    def f(self, name, value):
        self.fields.append((name, value))
        return self


# ---------------------------------------------------------------- 对象表
objects = {}  # id -> Obj（防 ID 碰撞）


def add(obj):
    if obj.id in objects:
        raise SystemExit(f"ID 碰撞：{obj.id}（{obj.comment}）")
    objects[obj.id] = obj
    return obj


def file_type(path):
    if path.endswith(".swift"):
        return "sourcecode.swift"
    if path.endswith(".c"):
        return "sourcecode.c.c"
    if path.endswith(".h"):
        return "sourcecode.c.h"
    if path.endswith(".xcframework"):
        return "wrapper.xcframework"
    if path == "RimeData":
        return "folder"
    if path.endswith(".plist"):
        return "text.plist.xml"
    if path.endswith(".entitlements"):
        return "text.plist.entitlements"
    if path.endswith(".xcassets"):
        return "folder.assetcatalog"
    if path.endswith(".md"):
        return "text"
    if path.endswith(".yaml"):
        return "text"
    return "file"


def fileref(path, explicit=None, built=False):
    """PBXFileReference。built=True 表示产物（BUILT_PRODUCTS_DIR）。"""
    name = os.path.basename(path)
    if built:
        o = Obj(f"product:{path}", name, "PBXFileReference")
        o.f("explicitFileType", q(explicit))
        o.f("includeInIndex", "0")
        o.f("path", q(name))
        o.f("sourceTree", "BUILT_PRODUCTS_DIR")
    else:
        o = Obj(f"file:{path}", name, "PBXFileReference")
        o.f("lastKnownFileType", q(file_type(path)))
        o.f("path", q(name))
        o.f("sourceTree", q("<group>"))
    return add(o)


def group(key, name, children, path=None):
    o = Obj(f"group:{key}", name, "PBXGroup")
    o.f("children", lst([f"{c.id} /* {c.comment} */" for c in children], 3))
    if path is not None:
        o.f("path", q(path))
    o.f("sourceTree", q("<group>"))
    return add(o)


def phase(key, name, isa, files, extra=()):
    o = Obj(f"phase:{key}", name, isa)
    # buildActionMask 只有 Copy/Shell 脚本阶段才有，Sources/Frameworks/
    # Resources 阶段没有（Xcode 写出时也不会给它们加）。
    if isa == "PBXCopyFilesBuildPhase":
        o.f("buildActionMask", "2147483647")
    o.f("files", lst([f"{f.id} /* {f.comment} */" for f in files], 3))
    for k, v in extra:
        o.f(k, v)
    o.f("runOnlyForDeploymentPostprocessing", "0")
    return add(o)


def config(key, name, settings):
    o = Obj(f"config:{key}", name, "XCBuildConfiguration")
    lines = ["{"]
    for k, v in settings:
        if isinstance(v, list):
            lines.append(f"\t\t\t\t{k} = {lst([q(x) for x in v], 4)};")
        else:
            lines.append(f"\t\t\t\t{k} = {q(v)};")
    lines.append("\t\t\t}")
    o.f("buildSettings", "\n".join(lines))
    o.f("name", q(name))
    return add(o)


def config_list(key, name, configs):
    o = Obj(f"configlist:{key}", name, "XCConfigurationList")
    o.f("buildConfigurations", lst([f"{c.id} /* {c.comment} */" for c in configs], 3))
    o.f("defaultConfigurationIsVisible", "0")
    o.f("defaultConfigurationName", "Release")
    return add(o)


# ---------------------------------------------------------------- 生成
def main():
    all_files = (
        APP_SWIFT + KEYBOARD_SWIFT + RIME_FILES
        + APP_FILES + KEYBOARD_FILES + TOP_FILES
    )
    check_exists(all_files)

    global fileref_ids
    fileref_ids = {}
    for p in all_files:
        fileref_ids[p] = fileref(p).id
    # 构建机现场生成的文件：本地不存在也不报错，仍需建文件引用。
    for p in sorted(OPTIONAL_PATHS):
        fileref_ids[p] = fileref(p).id

    # 产物文件引用
    app_product = fileref("XieJian.app", explicit="wrapper.application", built=True)
    ext_product = fileref("XieJianKeyboard.appex", explicit="wrapper.app-extension", built=True)

    # ---- BuildFile（同一文件在两个 target 各有一份 BuildFile，但 fileRef 相同）
    def buildfiles_for(paths, tag):
        out = []
        for p in paths:
            bf = Obj(f"build:{tag}:{p}", os.path.basename(p), "PBXBuildFile")
            bf.f("fileRef", f"{fileref_ids[p]} /* {os.path.basename(p)} */")
            out.append(add(bf))
        return out

    app_sources = buildfiles_for(APP_SWIFT, "app")
    # RimeBridge.h 是桥接头，只进文件引用和分组，不进 Sources 编译。
    ext_sources = buildfiles_for(
        KEYBOARD_SWIFT + ["Keyboard/Rime/RimeBridge.c", "Keyboard/Rime/RimeEngine.swift"], "ext")
    app_resources = buildfiles_for(["App/Assets.xcassets"], "app")
    # librime 静态库进 ext 的 Frameworks phase；RimeData 进 ext 的 Resources phase。
    xcframework_bf = Obj("build:ext:librime", "librime-static.xcframework", "PBXBuildFile")
    xcframework_bf.f("fileRef", f"{fileref_ids['Vendor/librime-static.xcframework']} /* librime-static.xcframework */")
    add(xcframework_bf)
    rimedata_bf = Obj("build:ext:rimedata", "RimeData", "PBXBuildFile")
    rimedata_bf.f("fileRef", f"{fileref_ids['RimeData']} /* RimeData */")
    add(rimedata_bf)
    ext_resources = [rimedata_bf]
    # 嵌 appex 的 BuildFile（带标准属性）
    embed_bf = Obj("build:embed:appex", "XieJianKeyboard.appex", "PBXBuildFile")
    embed_bf.f("fileRef", f"{ext_product.id} /* XieJianKeyboard.appex */")
    embed_bf.f("settings", "{ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }")
    add(embed_bf)

    # ---- Phase
    app_sources_phase = phase("app:sources", "Sources", "PBXSourcesBuildPhase", app_sources)
    app_frameworks_phase = phase("app:frameworks", "Frameworks", "PBXFrameworksBuildPhase", [])
    app_resources_phase = phase("app:resources", "Resources", "PBXResourcesBuildPhase", app_resources)
    app_embed_phase = phase(
        "app:embed", "Embed App Extensions", "PBXCopyFilesBuildPhase", [embed_bf],
        extra=[("dstPath", '""'), ("dstSubfolderSpec", "13"), ("name", '"Embed App Extensions"')],
    )
    ext_sources_phase = phase("ext:sources", "Sources", "PBXSourcesBuildPhase", ext_sources)
    ext_frameworks_phase = phase("ext:frameworks", "Frameworks", "PBXFrameworksBuildPhase", [xcframework_bf])
    ext_resources_phase = phase("ext:resources", "Resources", "PBXResourcesBuildPhase", ext_resources)

    # ---- 配置
    project_debug = config("project:Debug", "Debug", [
        ("CLANG_ENABLE_MODULES", "YES"),
        ("DEBUG_INFORMATION_FORMAT", "dwarf"),
        ("ENABLE_TESTABILITY", "YES"),
        ("GCC_OPTIMIZATION_LEVEL", "0"),
        ("GCC_PREPROCESSOR_DEFINITIONS", ["DEBUG=1", "$(inherited)"]),
        ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
        ("MTL_ENABLE_DEBUG_INFO", "INCLUDE_SOURCE"),
        ("ONLY_ACTIVE_ARCH", "YES"),
        ("SDKROOT", "iphoneos"),
        ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "DEBUG"),
        ("SWIFT_OPTIMIZATION_LEVEL", "-Onone"),
        ("SWIFT_VERSION", "5.0"),
    ])
    project_release = config("project:Release", "Release", [
        ("CLANG_ENABLE_MODULES", "YES"),
        ("COPY_PHASE_STRIP", "YES"),
        ("DEBUG_INFORMATION_FORMAT", "dwarf-with-dsym"),
        ("ENABLE_NS_ASSERTIONS", "NO"),
        ("GCC_OPTIMIZATION_LEVEL", "s"),
        ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
        ("MTL_ENABLE_DEBUG_INFO", "NO"),
        ("SDKROOT", "iphoneos"),
        ("SWIFT_COMPILATION_MODE", "wholemodule"),
        ("SWIFT_OPTIMIZATION_LEVEL", "-O"),
        ("SWIFT_VERSION", "5.0"),
    ])
    project_configs = config_list("project", "Build configuration list for PBXProject \"XieJian\"",
                                  [project_debug, project_release])

    def target_configs(key, name, extra_debug, extra_release):
        base = [
            ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
            ("MARKETING_VERSION", "0.3.0"),
            ("CURRENT_PROJECT_VERSION", "1"),
            ("SWIFT_VERSION", "5.0"),
            ("TARGETED_DEVICE_FAMILY", "1,2"),
        ]
        debug = config(f"{key}:Debug", "Debug", base + extra_debug)
        release = config(f"{key}:Release", "Release", base + extra_release)
        return config_list(key, f"Build configuration list for PBXNativeTarget \"{name}\"",
                           [debug, release])

    app_configs = target_configs("app", "XieJian", [
        ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
        ("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME", "AccentColor"),
        ("CODE_SIGN_ENTITLEMENTS", "App/XieJian.entitlements"),
        ("CODE_SIGN_STYLE", "Automatic"),
        ("GENERATE_INFOPLIST_FILE", "NO"),
        ("INFOPLIST_FILE", "App/Info.plist"),
        ("LD_RUNPATH_SEARCH_PATHS", ["$(inherited)", "@executable_path/Frameworks"]),
        ("PRODUCT_BUNDLE_IDENTIFIER", "dev.xiejian.app.XieJian"),
        ("PRODUCT_NAME", "$(TARGET_NAME)"),
    ], [
        ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
        ("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME", "AccentColor"),
        ("CODE_SIGN_ENTITLEMENTS", "App/XieJian.entitlements"),
        ("CODE_SIGN_STYLE", "Automatic"),
        ("GENERATE_INFOPLIST_FILE", "NO"),
        ("INFOPLIST_FILE", "App/Info.plist"),
        ("LD_RUNPATH_SEARCH_PATHS", ["$(inherited)", "@executable_path/Frameworks"]),
        ("PRODUCT_BUNDLE_IDENTIFIER", "dev.xiejian.app.XieJian"),
        ("PRODUCT_NAME", "$(TARGET_NAME)"),
    ])
    ext_configs = target_configs("ext", "XieJianKeyboard", [
        ("APPLICATION_EXTENSION_API_ONLY", "YES"),
        ("CODE_SIGN_ENTITLEMENTS", "Keyboard/Keyboard.entitlements"),
        ("CODE_SIGN_STYLE", "Automatic"),
        ("GENERATE_INFOPLIST_FILE", "NO"),
        ("INFOPLIST_FILE", "Keyboard/Info.plist"),
        ("LD_RUNPATH_SEARCH_PATHS", ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"]),
        ("PRODUCT_BUNDLE_IDENTIFIER", "dev.xiejian.app.XieJian.Keyboard"),
        ("PRODUCT_NAME", "$(TARGET_NAME)"),
        ("FRAMEWORK_SEARCH_PATHS", ["$(inherited)", "$(PROJECT_DIR)/Vendor"]),
        ("HEADER_SEARCH_PATHS", ["$(inherited)", "$(PROJECT_DIR)/Vendor/librime-static.xcframework/ios-arm64/Headers"]),
        ("OTHER_LDFLAGS", ["$(inherited)", "-lc++"]),
        ("SWIFT_OBJC_BRIDGING_HEADER", "Keyboard/Rime/RimeBridge.h"),
    ], [
        ("APPLICATION_EXTENSION_API_ONLY", "YES"),
        ("CODE_SIGN_ENTITLEMENTS", "Keyboard/Keyboard.entitlements"),
        ("CODE_SIGN_STYLE", "Automatic"),
        ("GENERATE_INFOPLIST_FILE", "NO"),
        ("INFOPLIST_FILE", "Keyboard/Info.plist"),
        ("LD_RUNPATH_SEARCH_PATHS", ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"]),
        ("PRODUCT_BUNDLE_IDENTIFIER", "dev.xiejian.app.XieJian.Keyboard"),
        ("PRODUCT_NAME", "$(TARGET_NAME)"),
        ("FRAMEWORK_SEARCH_PATHS", ["$(inherited)", "$(PROJECT_DIR)/Vendor"]),
        ("HEADER_SEARCH_PATHS", ["$(inherited)", "$(PROJECT_DIR)/Vendor/librime-static.xcframework/ios-arm64/Headers"]),
        ("OTHER_LDFLAGS", ["$(inherited)", "-lc++"]),
        ("SWIFT_OBJC_BRIDGING_HEADER", "Keyboard/Rime/RimeBridge.h"),
    ])

    # ---- Target（先建占位，后填依赖）
    app_target = Obj("target:app", "XieJian", "PBXNativeTarget")
    ext_target = Obj("target:ext", "XieJianKeyboard", "PBXNativeTarget")
    add(app_target)
    add(ext_target)

    # app -> ext 依赖
    proxy = Obj("proxy:app->ext", "PBXContainerItemProxy", "PBXContainerItemProxy")
    proxy.f("containerPortal", None)  # 下面填 project id
    proxy.f("proxyType", "1")
    proxy.f("remoteGlobalIDString", ext_target.id)
    proxy.f("remoteInfo", "XieJianKeyboard")
    add(proxy)
    dep = Obj("dep:app->ext", "XieJianKeyboard", "PBXTargetDependency")
    dep.f("target", f"{ext_target.id} /* XieJianKeyboard */")
    dep.f("targetProxy", f"{proxy.id} /* PBXContainerItemProxy */")
    add(dep)

    app_target.f("buildConfigurationList", f"{app_configs.id} /* Build configuration list for PBXNativeTarget \"XieJian\" */")
    app_target.f("buildPhases", lst([
        f"{app_sources_phase.id} /* Sources */",
        f"{app_frameworks_phase.id} /* Frameworks */",
        f"{app_resources_phase.id} /* Resources */",
        f"{app_embed_phase.id} /* Embed App Extensions */",
    ], 3))
    app_target.f("buildRules", "( )")
    app_target.f("dependencies", lst([f"{dep.id} /* XieJianKeyboard */"], 3))
    app_target.f("name", "XieJian")
    app_target.f("productName", "XieJian")
    app_target.f("productReference", f"{app_product.id} /* XieJian.app */")
    app_target.f("productType", '"com.apple.product-type.application"')

    ext_target.f("buildConfigurationList", f"{ext_configs.id} /* Build configuration list for PBXNativeTarget \"XieJianKeyboard\" */")
    ext_target.f("buildPhases", lst([
        f"{ext_sources_phase.id} /* Sources */",
        f"{ext_frameworks_phase.id} /* Frameworks */",
        f"{ext_resources_phase.id} /* Resources */",
    ], 3))
    ext_target.f("buildRules", "( )")
    ext_target.f("dependencies", "( )")
    ext_target.f("name", "XieJianKeyboard")
    ext_target.f("productName", "XieJianKeyboard")
    ext_target.f("productReference", f"{ext_product.id} /* XieJianKeyboard.appex */")
    ext_target.f("productType", '"com.apple.product-type.app-extension"')

    # ---- Group
    def refs(paths):
        return [objects[fileref_ids[p]] for p in paths]

    app_models = group("app:Models", "Models", refs(["App/Models/SettingsStore.swift"]), path="Models")
    app_views = group("app:Views", "Views", refs([
        "App/Views/ContentView.swift", "App/Views/ExperienceView.swift",
        "App/Views/SetupWizardView.swift",
        "App/Views/SettingsView.swift", "App/Views/VoiceSettingsView.swift",
        "App/Views/UserWordsView.swift", "App/Views/PrivacyView.swift",
        "App/Views/FAQView.swift",
    ]), path="Views")
    app_group = group("app", "App", [
        objects[fileref_ids["App/XieJianApp.swift"]], app_models, app_views,
        objects[fileref_ids["App/Info.plist"]],
        objects[fileref_ids["App/XieJian.entitlements"]],
        objects[fileref_ids["App/Assets.xcassets"]],
    ], path="App")
    kb_views = group("kb:Views", "Views", refs([
        "Keyboard/Views/CandidateBarView.swift", "Keyboard/Views/KeyButton.swift",
        "Keyboard/Views/KeyboardView.swift", "Keyboard/Views/SymbolsView.swift",
    ]), path="Views")
    kb_rime = group("kb:Rime", "Rime", refs(RIME_FILES), path="Rime")
    kb_group = group("kb", "Keyboard", [
        objects[fileref_ids["Keyboard/KeyboardViewController.swift"]], kb_views, kb_rime,
        objects[fileref_ids["Keyboard/Info.plist"]],
        objects[fileref_ids["Keyboard/Keyboard.entitlements"]],
    ], path="Keyboard")
    vendor_group = group("vendor", "Vendor", [
        objects[fileref_ids["Vendor/librime-static.xcframework"]],
    ], path="Vendor")
    products_group = group("products", "Products", [app_product, ext_product])
    main_group = group("main", "XieJian", [
        app_group, kb_group, vendor_group, products_group,
        objects[fileref_ids["RimeData"]],
        objects[fileref_ids["README.md"]],
        objects[fileref_ids["codemagic.yaml"]],
    ])

    # ---- Project（最后建，拿到所有 id）
    project = Obj("project", "Project object", "PBXProject")
    add(project)
    # 补 proxy 的 containerPortal
    proxy.fields[0] = ("containerPortal", f"{project.id} /* Project object */")
    project.f("attributes", """{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1700;
\t\t\t\tLastUpgradeCheck = 1700;
\t\t\t\tTargetAttributes = {
\t\t\t\t\t%s = {
\t\t\t\t\t\tCreatedOnToolsVersion = 17.0;
\t\t\t\t\t};
\t\t\t\t\t%s = {
\t\t\t\t\t\tCreatedOnToolsVersion = 17.0;
\t\t\t\t\t};
\t\t\t\t};
\t\t\t}""" % (app_target.id, ext_target.id))
    project.f("buildConfigurationList", f"{project_configs.id} /* Build configuration list for PBXProject \"XieJian\" */")
    project.f("compatibilityVersion", '"Xcode 14.0"')
    project.f("developmentRegion", "en")
    project.f("hasScannedForEncodings", "0")
    project.f("knownRegions", lst(["en", "Base", "zh-Hans"], 3))
    project.f("mainGroup", f"{main_group.id} /* XieJian */")
    project.f("productRefGroup", f"{products_group.id} /* Products */")
    project.f("projectDirPath", '""')
    project.f("projectRoot", '""')
    project.f("targets", lst([
        f"{app_target.id} /* XieJian */",
        f"{ext_target.id} /* XieJianKeyboard */",
    ], 3))

    # ---- 写出 pbxproj
    sections = [
        ("PBXBuildFile", lambda o: o.isa == "PBXBuildFile"),
        ("PBXContainerItemProxy", lambda o: o.isa == "PBXContainerItemProxy"),
        ("PBXCopyFilesBuildPhase", lambda o: o.isa == "PBXCopyFilesBuildPhase"),
        ("PBXFileReference", lambda o: o.isa == "PBXFileReference"),
        ("PBXFrameworksBuildPhase", lambda o: o.isa == "PBXFrameworksBuildPhase"),
        ("PBXGroup", lambda o: o.isa == "PBXGroup"),
        ("PBXNativeTarget", lambda o: o.isa == "PBXNativeTarget"),
        ("PBXProject", lambda o: o.isa == "PBXProject"),
        ("PBXResourcesBuildPhase", lambda o: o.isa == "PBXResourcesBuildPhase"),
        ("PBXSourcesBuildPhase", lambda o: o.isa == "PBXSourcesBuildPhase"),
        ("PBXTargetDependency", lambda o: o.isa == "PBXTargetDependency"),
        ("XCBuildConfiguration", lambda o: o.isa == "XCBuildConfiguration"),
        ("XCConfigurationList", lambda o: o.isa == "XCConfigurationList"),
    ]
    out = ["// !$*UTF8*$!", "{"]
    out.append("\tarchiveVersion = 1;")
    out.append("\tclasses = {")
    out.append("\t};")
    out.append("\tobjectVersion = 56;")
    out.append("\tobjects = {")
    for name, pred in sections:
        members = sorted([o for o in objects.values() if pred(o)], key=lambda o: o.id)
        if not members:
            continue
        out.append("")
        out.append(f"/* Begin {name} section */")
        for o in members:
            out.append(f"\t\t{o.id} /* {o.comment} */ = {{")
            out.append(f"\t\t\tisa = {o.isa};")
            for fname, fvalue in o.fields:
                if fvalue is None:
                    continue
                if "\n" in fvalue:
                    # 多行值（buildSettings / attributes）：首行后直接接
                    lines = fvalue.split("\n")
                    out.append(f"\t\t\t{fname} = {lines[0]}")
                    out.extend(lines[1:])
                    out.append("\t\t\t;")
                else:
                    out.append(f"\t\t\t{fname} = {fvalue};")
            out.append("\t\t};")
        out.append(f"/* End {name} section */")
    out.append("\t};")
    out.append(f"\trootObject = {project.id} /* Project object */;")
    out.append("}")

    os.makedirs(XCODEPROJ, exist_ok=True)
    pbxproj_path = os.path.join(XCODEPROJ, "project.pbxproj")
    with open(pbxproj_path, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")

    # ---- 写出 scheme
    os.makedirs(SCHEMES_DIR, exist_ok=True)
    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1700"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target.id}"
               BuildableName = "XieJian.app"
               BlueprintName = "XieJian"
               ReferencedContainer = "container:XieJian.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ext_target.id}"
               BuildableName = "XieJianKeyboard.appex"
               BlueprintName = "XieJianKeyboard"
               ReferencedContainer = "container:XieJian.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target.id}"
            BuildableName = "XieJian.app"
            BlueprintName = "XieJian"
            ReferencedContainer = "container:XieJian.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target.id}"
            BuildableName = "XieJian.app"
            BlueprintName = "XieJian"
            ReferencedContainer = "container:XieJian.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    with open(os.path.join(SCHEMES_DIR, "XieJian.xcscheme"), "w", encoding="utf-8") as f:
        f.write(scheme)

    print(f"对象数：{len(objects)}")
    print(f"写出：{pbxproj_path}")
    print(f"写出：{os.path.join(SCHEMES_DIR, 'XieJian.xcscheme')}")


if __name__ == "__main__":
    main()

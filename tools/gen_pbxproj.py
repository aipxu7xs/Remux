#!/usr/bin/env python3
"""Generate Remux.xcodeproj/project.pbxproj (hand-written, no Xcode on this machine).

Deterministic UUIDs: md5 of a stable name, first 24 hex chars, upper-case.
Run: python3 tools/gen_pbxproj.py  (writes Remux.xcodeproj/project.pbxproj)
Verify: plutil -lint Remux.xcodeproj/project.pbxproj
"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Remux.xcodeproj", "project.pbxproj")


def uid(name: str) -> str:
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()


# ---------------------------------------------------------------- files
# (group, filename, lastKnownFileType)
APP_FILES = [
    ("Remux", "RemuxApp.swift", "sourcecode.swift"),
    ("Remux", "ContentView.swift", "sourcecode.swift"),
    ("Remux", "ConversionStore.swift", "sourcecode.swift"),
    ("Remux", "Assets.xcassets", "folder.assetcatalog"),
    ("Remux", "Info.plist", "text.plist.xml"),
    ("Remux", "PrivacyInfo.xcprivacy", "text.plist.xml"),
]
SHARED_FILES = [
    ("Shared", "Models.swift", "sourcecode.swift"),
    ("Shared", "MediaProbe.swift", "sourcecode.swift"),
    ("Shared", "ConversionEngine.swift", "sourcecode.swift"),
]
EXT_FILES = [
    ("RemuxShareExtension", "ShareViewController.swift", "sourcecode.swift"),
    ("RemuxShareExtension", "Info.plist", "text.plist.xml"),
    ("RemuxShareExtension", "PrivacyInfo.xcprivacy", "text.plist.xml"),
]

APP_SOURCES = ["RemuxApp.swift", "ContentView.swift", "ConversionStore.swift",
               "Models.swift", "MediaProbe.swift", "ConversionEngine.swift"]
EXT_SOURCES = ["ShareViewController.swift",
               "Models.swift", "MediaProbe.swift", "ConversionEngine.swift"]
APP_RESOURCES = ["Assets.xcassets", "PrivacyInfo.xcprivacy"]
EXT_RESOURCES = ["PrivacyInfo.xcprivacy"]

# ---------------------------------------------------------------- ids
P = {
    "project": uid("PBXProject:Remux"),
    "mainGroup": uid("PBXGroup:main"),
    "appGroup": uid("PBXGroup:Remux"),
    "sharedGroup": uid("PBXGroup:Shared"),
    "extGroup": uid("PBXGroup:RemuxShareExtension"),
    "productsGroup": uid("PBXGroup:Products"),
    "appTarget": uid("PBXNativeTarget:Remux"),
    "extTarget": uid("PBXNativeTarget:RemuxShareExtension"),
    "appProduct": uid("PBXFileReference:Remux.app"),
    "extProduct": uid("PBXFileReference:RemuxShareExtension.appex"),
    "appSources": uid("PBXSourcesBuildPhase:Remux"),
    "extSources": uid("PBXSourcesBuildPhase:RemuxShareExtension"),
    "appFrameworks": uid("PBXFrameworksBuildPhase:Remux"),
    "extFrameworks": uid("PBXFrameworksBuildPhase:RemuxShareExtension"),
    "appResources": uid("PBXResourcesBuildPhase:Remux"),
    "extResources": uid("PBXResourcesBuildPhase:RemuxShareExtension"),
    "embedExt": uid("PBXCopyFilesBuildPhase:EmbedAppExtensions"),
    "targetDep": uid("PBXTargetDependency:Remux->RemuxShareExtension"),
    "containerProxy": uid("PBXContainerItemProxy:RemuxShareExtension"),
    "remotePkg": uid("XCRemoteSwiftPackageReference:ffmpeg-kit"),
    "pkgProductApp": uid("XCSwiftPackageProductDependency:ffmpegkit:Remux"),
    "pkgProductExt": uid("XCSwiftPackageProductDependency:ffmpegkit:RemuxShareExtension"),
    "projDebug": uid("XCBuildConfiguration:Project:Debug"),
    "projRelease": uid("XCBuildConfiguration:Project:Release"),
    "appDebug": uid("XCBuildConfiguration:Remux:Debug"),
    "appRelease": uid("XCBuildConfiguration:Remux:Release"),
    "extDebug": uid("XCBuildConfiguration:RemuxShareExtension:Debug"),
    "extRelease": uid("XCBuildConfiguration:RemuxShareExtension:Release"),
    "projList": uid("XCConfigurationList:Project"),
    "appList": uid("XCConfigurationList:Remux"),
    "extList": uid("XCConfigurationList:RemuxShareExtension"),
}

FILE_REFS = {}   # filename -> uuid
BUILD_FILES = {}  # (target, filename) -> uuid


SHARED_NAMES = {name for _, name, _ in SHARED_FILES}


def fileref(group, name):
    return uid("PBXFileReference:" + group + "/" + name)


def fref_for(target, name):
    # shared sources live in the Shared group; everything else in the target's own group
    if name in SHARED_NAMES:
        return fileref("Shared", name)
    return fileref("Remux" if target == "Remux" else "RemuxShareExtension", name)


def buildfile(target, name):
    return uid("PBXBuildFile:%s:%s" % (target, name))


lines = []
add = lines.append


def section(name):
    add("/* Begin %s section */" % name)


def end_section(name):
    add("/* End %s section */" % name)


# ================================================================ header
add("// !$*UTF8*$!")
add("{")
add("\tarchiveVersion = 1;")
add("\tclasses = {")
add("\t};")
add("\tobjectVersion = 56;")
add("\tobjects = {")

# ================================================================ PBXBuildFile
section("PBXBuildFile")
# app sources
for f in APP_SOURCES:
    bf = buildfile("Remux", f)
    BUILD_FILES[("Remux", f)] = bf
    add("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("Remux", f), f))
# ext sources
for f in EXT_SOURCES:
    bf = buildfile("RemuxShareExtension", f)
    BUILD_FILES[("RemuxShareExtension", f)] = bf
    add("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("RemuxShareExtension", f), f))
# frameworks (ffmpegkit product, both targets; real Xcode uses productRef, not fileRef, and one product dep per target)
for t, key in (("Remux", "pkgProductApp"), ("RemuxShareExtension", "pkgProductExt")):
    bf = buildfile(t, "ffmpegkit")
    BUILD_FILES[(t, "ffmpegkit")] = bf
    add("\t\t%s /* ffmpegkit in Frameworks */ = {isa = PBXBuildFile; productRef = %s /* ffmpegkit */; };"
        % (bf, P[key]))
# resources
for f in APP_RESOURCES:
    bf = buildfile("Remux", f)
    BUILD_FILES[("Remux", f)] = bf
    add("\t\t%s /* %s in Resources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("Remux", f), f))
for f in EXT_RESOURCES:
    bf = buildfile("RemuxShareExtension", f)
    BUILD_FILES[("RemuxShareExtension", f)] = bf
    add("\t\t%s /* %s in Resources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("RemuxShareExtension", f), f))
# embed app extension
bf = buildfile("Remux", "RemuxShareExtension.appex")
BUILD_FILES[("Remux", "RemuxShareExtension.appex")] = bf
add("\t\t%s /* RemuxShareExtension.appex in Embed App Extensions */ = {isa = PBXBuildFile; fileRef = %s /* RemuxShareExtension.appex */; settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; };"
    % (bf, P["extProduct"]))
end_section("PBXBuildFile")
add("")

# ================================================================ PBXContainerItemProxy
section("PBXContainerItemProxy")
add("\t\t%s = {isa = PBXContainerItemProxy; containerPortal = %s /* Remux.xcodeproj */; proxyType = 1; remoteGlobalIDString = %s; remoteInfo = RemuxShareExtension; };"
    % (P["containerProxy"], P["project"], P["extTarget"]))
end_section("PBXContainerItemProxy")
add("")

# ================================================================ PBXCopyFilesBuildPhase
section("PBXCopyFilesBuildPhase")
add("\t\t%s /* Embed App Extensions */ = {isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = \"\"; dstSubfolderSpec = 13; files = ("
    % P["embedExt"])
add("\t\t\t%s /* RemuxShareExtension.appex in Embed App Extensions */," % BUILD_FILES[("Remux", "RemuxShareExtension.appex")])
add("\t\t); name = \"Embed App Extensions\"; runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXCopyFilesBuildPhase")
add("")

# ================================================================ PBXFileReference
section("PBXFileReference")
for group, name, ftype in APP_FILES + SHARED_FILES + EXT_FILES:
    FILE_REFS[(group, name)] = fileref(group, name)
    add("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = %s; path = %s; sourceTree = \"<group>\"; };"
        % (fileref(group, name), name, ftype, name))
add("\t\t%s /* Remux.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Remux.app; sourceTree = BUILT_PRODUCTS_DIR; };"
    % P["appProduct"])
add("\t\t%s /* RemuxShareExtension.appex */ = {isa = PBXFileReference; explicitFileType = wrapper.app-extension; includeInIndex = 0; path = RemuxShareExtension.appex; sourceTree = BUILT_PRODUCTS_DIR; };"
    % P["extProduct"])
end_section("PBXFileReference")
add("")

# ================================================================ PBXFrameworksBuildPhase
section("PBXFrameworksBuildPhase")
for t, phase in (("Remux", P["appFrameworks"]), ("RemuxShareExtension", P["extFrameworks"])):
    add("\t\t%s /* Frameworks */ = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ("
        % phase)
    add("\t\t\t%s /* ffmpegkit in Frameworks */," % BUILD_FILES[(t, "ffmpegkit")])
    add("\t\t); runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXFrameworksBuildPhase")
add("")

# ================================================================ PBXGroup
section("PBXGroup")
add("\t\t%s = {isa = PBXGroup; children = ("
    % P["mainGroup"])
for g in (P["appGroup"], P["sharedGroup"], P["extGroup"], P["productsGroup"]):
    add("\t\t\t%s," % g)
add("\t\t); sourceTree = \"<group>\"; };")
add("\t\t%s /* Remux */ = {isa = PBXGroup; children = (" % P["appGroup"])
for group, name, _ in APP_FILES:
    add("\t\t\t%s /* %s */," % (fileref(group, name), name))
add("\t\t); path = Remux; sourceTree = \"<group>\"; };")
add("\t\t%s /* Shared */ = {isa = PBXGroup; children = (" % P["sharedGroup"])
for group, name, _ in SHARED_FILES:
    add("\t\t\t%s /* %s */," % (fileref(group, name), name))
add("\t\t); path = Shared; sourceTree = \"<group>\"; };")
add("\t\t%s /* RemuxShareExtension */ = {isa = PBXGroup; children = (" % P["extGroup"])
for group, name, _ in EXT_FILES:
    add("\t\t\t%s /* %s */," % (fileref(group, name), name))
add("\t\t); path = RemuxShareExtension; sourceTree = \"<group>\"; };")
add("\t\t%s /* Products */ = {isa = PBXGroup; children = (" % P["productsGroup"])
add("\t\t\t%s /* Remux.app */," % P["appProduct"])
add("\t\t\t%s /* RemuxShareExtension.appex */," % P["extProduct"])
add("\t\t); name = Products; sourceTree = \"<group>\"; };")
end_section("PBXGroup")
add("")

# ================================================================ PBXNativeTarget
section("PBXNativeTarget")
add("\t\t%s /* Remux */ = {isa = PBXNativeTarget; buildConfigurationList = %s /* Build configuration list for PBXNativeTarget \"Remux\" */; buildPhases = ("
    % (P["appTarget"], P["appList"]))
for ph in (P["appSources"], P["appFrameworks"], P["appResources"], P["embedExt"]):
    add("\t\t\t%s," % ph)
add("\t\t); buildRules = (")
add("\t\t); dependencies = (")
add("\t\t\t%s /* PBXTargetDependency */," % P["targetDep"])
add("\t\t); name = Remux; packageProductDependencies = (")
add("\t\t\t%s /* ffmpegkit */," % P["pkgProductApp"])
add("\t\t); productName = Remux; productReference = %s /* Remux.app */; productType = \"com.apple.product-type.application\"; };"
    % P["appProduct"])
add("\t\t%s /* RemuxShareExtension */ = {isa = PBXNativeTarget; buildConfigurationList = %s /* Build configuration list for PBXNativeTarget \"RemuxShareExtension\" */; buildPhases = ("
    % (P["extTarget"], P["extList"]))
for ph in (P["extSources"], P["extFrameworks"], P["extResources"]):
    add("\t\t\t%s," % ph)
add("\t\t); buildRules = (")
add("\t\t); dependencies = (")
add("\t\t); name = RemuxShareExtension; packageProductDependencies = (")
add("\t\t\t%s /* ffmpegkit */," % P["pkgProductExt"])
add("\t\t); productName = RemuxShareExtension; productReference = %s /* RemuxShareExtension.appex */; productType = \"com.apple.product-type.app-extension\"; };"
    % P["extProduct"])
end_section("PBXNativeTarget")
add("")

# ================================================================ PBXProject
section("PBXProject")
add("\t\t%s /* Project object */ = {isa = PBXProject; attributes = {BuildIndependentTargetsInParallel = 1; LastUpgradeCheck = 1600; TargetAttributes = {"
    % P["project"])
add("\t\t\t%s = {CreatedOnToolsVersion = 16.0; };"
    % P["appTarget"])
add("\t\t\t%s = {CreatedOnToolsVersion = 16.0; };"
    % P["extTarget"])
add("\t\t}; }; buildConfigurationList = %s /* Build configuration list for PBXProject \"Remux\" */; compatibilityVersion = \"Xcode 14.0\"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = ("
    % P["projList"])
add("\t\t\ten,")
add("\t\t\tBase,")
add("\t\t); mainGroup = %s; packageReferences = (" % P["mainGroup"])
add("\t\t\t%s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */," % P["remotePkg"])
add("\t\t); productRefGroup = %s /* Products */; projectDirPath = \"\"; projectRoot = \"\"; targets = ("
    % P["productsGroup"])
add("\t\t\t%s /* Remux */," % P["appTarget"])
add("\t\t\t%s /* RemuxShareExtension */," % P["extTarget"])
add("\t\t); };")
end_section("PBXProject")
add("")

# ================================================================ PBXResourcesBuildPhase
section("PBXResourcesBuildPhase")
for t, phase, files in (("Remux", P["appResources"], APP_RESOURCES),
                        ("RemuxShareExtension", P["extResources"], EXT_RESOURCES)):
    add("\t\t%s /* Resources */ = {isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (" % phase)
    for f in files:
        add("\t\t\t%s /* %s in Resources */," % (BUILD_FILES[(t, f)], f))
    add("\t\t); runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXResourcesBuildPhase")
add("")

# ================================================================ PBXSourcesBuildPhase
section("PBXSourcesBuildPhase")
for t, phase, files in (("Remux", P["appSources"], APP_SOURCES),
                        ("RemuxShareExtension", P["extSources"], EXT_SOURCES)):
    add("\t\t%s /* Sources */ = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (" % phase)
    for f in files:
        add("\t\t\t%s /* %s in Sources */," % (BUILD_FILES[(t, f)], f))
    add("\t\t); runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXSourcesBuildPhase")
add("")

# ================================================================ PBXTargetDependency
section("PBXTargetDependency")
add("\t\t%s /* PBXTargetDependency */ = {isa = PBXTargetDependency; target = %s /* RemuxShareExtension */; targetProxy = %s /* PBXContainerItemProxy */; };"
    % (P["targetDep"], P["extTarget"], P["containerProxy"]))
end_section("PBXTargetDependency")
add("")

# ================================================================ XCBuildConfiguration
section("XCBuildConfiguration")


def config(uuid, name, settings):
    add("\t\t%s /* %s */ = {isa = XCBuildConfiguration; buildSettings = {" % (uuid, name))
    for k, v in settings.items():
        add("\t\t\t%s = %s;" % (k, v))
    add("\t\t}; name = %s; };" % name)


proj_common = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
    "CLANG_CXX_LANGUAGE_STANDARD": '"gnu++20"',
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_ENABLE_OBJC_WEAK": "YES",
    "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
    "CLANG_WARN_BOOL_CONVERSION": "YES",
    "CLANG_WARN_COMMA": "YES",
    "CLANG_WARN_CONSTANT_CONVERSION": "YES",
    "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
    "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_EMPTY_BODY": "YES",
    "CLANG_WARN_ENUM_CONVERSION": "YES",
    "CLANG_WARN_INFINITE_RECURSION": "YES",
    "CLANG_WARN_INT_CONVERSION": "YES",
    "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
    "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
    "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
    "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
    "CLANG_WARN_STRICT_PROTOTYPES": "YES",
    "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
    "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
    "CLANG_WARN_UNREACHABLE_CODE": "YES",
    "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
    "COPY_PHASE_STRIP": "NO",
    "CURRENT_PROJECT_VERSION": "1",
    "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_TESTABILITY": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": '("DEBUG=1", "$(inherited)",)',
    "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
    "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
    "GCC_WARN_UNDECLARED_SELECTOR": "YES",
    "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
    "GCC_WARN_UNUSED_FUNCTION": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
    "LOCALIZATION_PREFS": '""',
    "MARKETING_VERSION": "1.0.0",
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "MTL_FAST_MATH": "YES",
    "ONLY_ACTIVE_ARCH": "YES",
    "SDKROOT": "iphoneos",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
    "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"',
    "SWIFT_VERSION": "5.0",
}
proj_release = dict(proj_common)
proj_release.update({
    "COPY_PHASE_STRIP": "YES",
    "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
    "ENABLE_NS_ASSERTIONS": "NO",
    "ENABLE_TESTABILITY": "NO",
    "GCC_OPTIMIZATION_LEVEL": "s",
    "GCC_PREPROCESSOR_DEFINITIONS": '"$(inherited)"',
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "ONLY_ACTIVE_ARCH": "NO",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '""',
    "SWIFT_OPTIMIZATION_LEVEL": '"-O"',
    "VALIDATE_PRODUCT": "YES",
})
config(P["projDebug"], "Debug", proj_common)
config(P["projRelease"], "Release", proj_release)

app_common = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "INFOPLIST_FILE": "Remux/Info.plist",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks",)',
    "PRODUCT_BUNDLE_IDENTIFIER": "com.aipxu7xs.Remux",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SWIFT_EMBED_LIBRARIES_WITH_INSTALL": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
config(P["appDebug"], "Debug", app_common)
config(P["appRelease"], "Release", app_common)

ext_common = {
    "APPLICATION_EXTENSION_API_ONLY": "YES",
    "CODE_SIGN_STYLE": "Automatic",
    "INFOPLIST_FILE": "RemuxShareExtension/Info.plist",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks",)',
    "PRODUCT_BUNDLE_IDENTIFIER": "com.aipxu7xs.Remux.ShareExtension",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SKIP_INSTALL": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
config(P["extDebug"], "Debug", ext_common)
config(P["extRelease"], "Release", ext_common)
end_section("XCBuildConfiguration")
add("")

# ================================================================ XCConfigurationList
section("XCConfigurationList")
for lid, name, dbg, rel in (
    (P["projList"], "Build configuration list for PBXProject \"Remux\"", P["projDebug"], P["projRelease"]),
    (P["appList"], "Build configuration list for PBXNativeTarget \"Remux\"", P["appDebug"], P["appRelease"]),
    (P["extList"], "Build configuration list for PBXNativeTarget \"RemuxShareExtension\"", P["extDebug"], P["extRelease"]),
):
    add("\t\t%s /* %s */ = {isa = XCConfigurationList; buildConfigurations = (" % (lid, name))
    add("\t\t\t%s /* Debug */," % dbg)
    add("\t\t\t%s /* Release */," % rel)
    add("\t\t); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; };")
end_section("XCConfigurationList")
add("")

# ================================================================ XCRemoteSwiftPackageReference
section("XCRemoteSwiftPackageReference")
add("\t\t%s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */ = {isa = XCRemoteSwiftPackageReference; repositoryURL = \"https://github.com/jaywcjlove/ffmpeg-kit\"; requirement = {kind = exactVersion; version = 1.7.0; }; };"
    % P["remotePkg"])
end_section("XCRemoteSwiftPackageReference")
add("")

# ================================================================ XCSwiftPackageProductDependency
section("XCSwiftPackageProductDependency")
add("\t\t%s /* ffmpegkit */ = {isa = XCSwiftPackageProductDependency; package = %s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */; productName = ffmpegkit; };"
    % (P["pkgProductApp"], P["remotePkg"]))
add("\t\t%s /* ffmpegkit */ = {isa = XCSwiftPackageProductDependency; package = %s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */; productName = ffmpegkit; };"
    % (P["pkgProductExt"], P["remotePkg"]))
end_section("XCSwiftPackageProductDependency")
add("")

# ================================================================ footer
add("\t};")
add("\trootObject = %s /* Project object */;" % P["project"])
add("}")

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w") as f:
    f.write("\n".join(lines) + "\n")
print("wrote", OUT, len(lines), "lines")

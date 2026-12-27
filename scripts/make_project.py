#!/usr/bin/env python3
"""Writes FinScout.xcodeproj. The folders are Xcode "synchronized" groups, so adding a Swift file needs no
project change; run this only when targets or build settings change. No third-party generator is needed."""
import hashlib, pathlib
root = pathlib.Path(__file__).resolve().parent.parent

def i(name): return hashlib.sha256(name.encode()).hexdigest()[:24].upper()

PERMISSIONS = {
    "NSCameraUsageDescription": "FinScout uses the camera to photograph a fish so you can identify it and add it to your journal. Photos stay on this iPhone.",
    "NSLocationWhenInUseUsageDescription": "FinScout uses your location to show nearby public fishing access and to suggest where a fish was caught. It stays on this iPhone.",
    "NSPhotoLibraryAddUsageDescription": "FinScout saves a catch card to your photo library when you ask it to.",
}
def q(s): return '"' + s.replace('"', '\\"') + '"'
def settings(d): return "{\n" + "".join(f"\t\t\t\t{k} = {v if v.isidentifier() else q(v)};\n" for k, v in sorted(d.items())) + "\t\t\t}"

common = {"ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ENABLE_MODULES": "YES", "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
          "SDKROOT": "iphoneos", "SWIFT_STRICT_CONCURRENCY": "complete", "SWIFT_EMIT_LOC_STRINGS": "YES",
          "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES", "GCC_WARN_UNUSED_VARIABLE": "YES", "ENABLE_STRICT_OBJC_MSGSEND": "YES"}
debug = {**common, "ONLY_ACTIVE_ARCH": "YES", "SWIFT_OPTIMIZATION_LEVEL": "-Onone", "ENABLE_TESTABILITY": "YES",
         "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG", "DEBUG_INFORMATION_FORMAT": "dwarf", "GCC_OPTIMIZATION_LEVEL": "0"}
release = {**common, "SWIFT_COMPILATION_MODE": "wholemodule", "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym", "VALIDATE_PRODUCT": "YES"}
app = {"PRODUCT_BUNDLE_IDENTIFIER": "$(FINSCOUT_BUNDLE_ID)", "PRODUCT_NAME": "$(TARGET_NAME)", "GENERATE_INFOPLIST_FILE": "YES",
       "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
       "INFOPLIST_KEY_CFBundleDisplayName": "FinScout", "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
       "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
       "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.sports",
       "INFOPLIST_KEY_ITSAppUsesNonExemptEncryption": "NO",
       "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
       "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad": "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
       "ENABLE_PREVIEWS": "YES", "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks",
       **{"INFOPLIST_KEY_" + k: v for k, v in PERMISSIONS.items()}}
uitest = {"PRODUCT_BUNDLE_IDENTIFIER": "$(FINSCOUT_BUNDLE_ID).uitests", "PRODUCT_NAME": "$(TARGET_NAME)",
          "GENERATE_INFOPLIST_FILE": "YES", "TEST_TARGET_NAME": "FinScout"}

def configs(name, d, r, base=False):
    ref = f"\t\t\tbaseConfigurationReference = {i('xcconfig')};\n" if base else ""
    out = ""
    for n, s in (("Debug", d), ("Release", r)):
        out += f"\t\t{i(name+n)} = {{\n\t\t\tisa = XCBuildConfiguration;\n{ref}\t\t\tbuildSettings = {settings(s)};\n\t\t\tname = {n};\n\t\t}};\n"
    out += f"\t\t{i(name+'list')} = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = ({i(name+'Debug')}, {i(name+'Release')});\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t}};\n"
    return out

LIBS = ["FinScoutCore", "FinScoutFixtures"]
def phase(name, isa, files=()):
    return f"\t\t{i(name)} = {{isa = {isa}; buildActionMask = 2147483647; files = ({', '.join(files)}); runOnlyForDeploymentPostprocessing = 0; }};\n"

body = ""
for l in LIBS:
    body += f"\t\t{i('bf'+l)} = {{isa = PBXBuildFile; productRef = {i('dep'+l)}; }};\n"
    body += f"\t\t{i('dep'+l)} = {{isa = XCSwiftPackageProductDependency; package = {i('pkg')}; productName = {l}; }};\n"
body += f"\t\t{i('pkg')} = {{isa = XCLocalSwiftPackageReference; relativePath = Packages/FinScoutKit; }};\n"
body += f"\t\t{i('xcconfig')} = {{isa = PBXFileReference; lastKnownFileType = text.xcconfig; name = Shared.xcconfig; path = Config/Shared.xcconfig; sourceTree = \"<group>\"; }};\n"
body += f"\t\t{i('appprod')} = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = FinScout.app; sourceTree = BUILT_PRODUCTS_DIR; }};\n"
body += f"\t\t{i('uiprod')} = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = FinScoutUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};\n"
for g in ("FinScout", "FinScoutUITests"):
    body += f"\t\t{i('sync'+g)} = {{isa = PBXFileSystemSynchronizedRootGroup; path = {g}; sourceTree = \"<group>\"; }};\n"
body += f"\t\t{i('products')} = {{isa = PBXGroup; children = ({i('appprod')}, {i('uiprod')}); name = Products; sourceTree = \"<group>\"; }};\n"
body += f"\t\t{i('main')} = {{isa = PBXGroup; children = ({i('syncFinScout')}, {i('syncFinScoutUITests')}, {i('xcconfig')}, {i('products')}); sourceTree = \"<group>\"; }};\n"
for t in ("app", "ui"):
    body += phase(t+"src", "PBXSourcesBuildPhase") + phase(t+"res", "PBXResourcesBuildPhase")
    body += phase(t+"fw", "PBXFrameworksBuildPhase", [i('bf'+l) for l in LIBS] if t == "app" else [])
def target(key, name, prod, ptype, sync, extra):
    return (f"\t\t{i(key+'target')} = {{\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = {i(key+'list')};\n"
            f"\t\t\tbuildPhases = ({i(key+'src')}, {i(key+'fw')}, {i(key+'res')});\n\t\t\tbuildRules = ();\n{extra}"
            f"\t\t\tfileSystemSynchronizedGroups = ({i('sync'+sync)});\n\t\t\tname = {name};\n\t\t\tproductName = {name};\n"
            f"\t\t\tproductReference = {i(prod)};\n\t\t\tproductType = \"{ptype}\";\n\t\t}};\n")
body += target("app", "FinScout", "appprod", "com.apple.product-type.application", "FinScout",
               f"\t\t\tdependencies = ();\n\t\t\tpackageProductDependencies = ({', '.join(i('dep'+l) for l in LIBS)});\n")
body += target("ui", "FinScoutUITests", "uiprod", "com.apple.product-type.bundle.ui-testing", "FinScoutUITests",
               f"\t\t\tdependencies = ({i('uidep')});\n")
body += f"\t\t{i('uidep')} = {{isa = PBXTargetDependency; target = {i('apptarget')}; targetProxy = {i('proxy')}; }};\n"
body += f"\t\t{i('proxy')} = {{isa = PBXContainerItemProxy; containerPortal = {i('project')}; proxyType = 1; remoteGlobalIDString = {i('apptarget')}; remoteInfo = FinScout; }};\n"
body += configs("proj", debug, release, True) + configs("app", app, app) + configs("ui", uitest, uitest)
body += (f"\t\t{i('project')} = {{\n\t\t\tisa = PBXProject;\n\t\t\tattributes = {{BuildIndependentTargetsInParallel = 1; LastSwiftUpdateCheck = 2700; LastUpgradeCheck = 2700; "
         f"TargetAttributes = {{{i('uitarget')} = {{TestTargetID = {i('apptarget')}; }}; }}; }};\n"
         f"\t\t\tbuildConfigurationList = {i('projlist')};\n\t\t\tdevelopmentRegion = en;\n\t\t\thasScannedForEncodings = 0;\n\t\t\tknownRegions = (en, Base);\n"
         f"\t\t\tmainGroup = {i('main')};\n\t\t\tminimizedProjectReferenceProxies = 1;\n\t\t\tpackageReferences = ({i('pkg')});\n\t\t\tpreferredProjectObjectVersion = 77;\n"
         f"\t\t\tproductRefGroup = {i('products')};\n\t\t\tprojectDirPath = \"\";\n\t\t\tprojectRoot = \"\";\n\t\t\ttargets = ({i('apptarget')}, {i('uitarget')});\n\t\t}};\n")
out = "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 77;\n\tobjects = {\n" + body + f"\t}};\n\trootObject = {i('project')};\n}}\n"
proj = root / "FinScout.xcodeproj"
(proj / "project.pbxproj").write_text(out)
(proj / "project.xcworkspace").mkdir(exist_ok=True)
(proj / "project.xcworkspace/contents.xcworkspacedata").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version="1.0">\n   <FileRef location="self:"></FileRef>\n</Workspace>\n')
def ref(k, n, p): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{i(k)}" BuildableName="{p}" BlueprintName="{n}" ReferencedContainer="container:FinScout.xcodeproj"/>'
A = ref("apptarget", "FinScout", "FinScout.app"); U = ref("uitarget", "FinScoutUITests", "FinScoutUITests.xctest")
sch = proj / "xcshareddata/xcschemes"; sch.mkdir(parents=True, exist_ok=True)
(sch / "FinScout.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{A}</BuildActionEntry>
   </BuildActionEntries></BuildAction>
   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
      <Testables><TestableReference skipped="NO">{U}</TestableReference></Testables>
   </TestAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">{A}</BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{A}</BuildableProductRunnable></ProfileAction>
   <AnalyzeAction buildConfiguration="Debug"/>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
print("wrote", proj)

#!/usr/bin/env python3
"""Mirror cycle 357 (macOS) — independent vectors.

Part A: Android numbers re-parsed from the SHA-verified
  a60b1d1c blobs (Root.kt + PeopleScreens.kt).
Part B: Swift structure of the dispatcher + radar screen +
  destination table + SessionView mount.
Part C: pbxproj referential validation (new IDs ...167).
Part D: scope negatives + V-910.1 + neighbours.

Usage: python3 hidden_files/c357/c357-vectors.py
Exit 0 iff every check passes. Log: hidden_files/c357/c357-vectors.log
"""
import hashlib
import os
import re
import subprocess
import sys

sys.path.insert(0, "/home/hatch/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files")
from vectors import swift_balance  # noqa: E402  (module import only; main() is guarded)

ROOT = "/home/hatch/workspace/linkpoint-repos-work/mac-seed"
C357 = os.path.join(ROOT, "hidden_files/c357")

passed = failed = 0
failures = []


def check(name, cond, note=""):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        failures.append(f"{name}: {note}")
        print(f"  FAIL: {name}: {note}")


def read(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def blob_sha(data: bytes) -> str:
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def strip_comments(src: str) -> str:
    """Swift/Kotlin-ish comment stripper for the scope-negative
    checks: removes // line comments and /* */ blocks, keeps
    string literals (so a word inside a string is not a hit)."""
    out = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j == -1 else j
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            i = n if j == -1 else j + 2
        elif c == '"':
            # string literal (\" escapes); keep it verbatim so
            # words inside strings still count as code text
            j = i + 1
            while j < n:
                if src[j] == "\\":
                    j += 2
                    continue
                if src[j] == '"':
                    break
                j += 1
            out.append(src[i:j + 1])
            i = j + 1
        else:
            out.append(c)
            i += 1
    return "".join(out)


# ---------------------------------------------------------------- Part A
print("Part A — Android blobs (a60b1d1c)")

root_kt = read(os.path.join(C357, "Root.kt")).encode()
people_kt = read(os.path.join(C357, "PeopleScreens.kt")).encode()
check("A01 Root.kt blob sha", blob_sha(root_kt) == "18fa1635f1171abffbc2b5e452f6180025ac969a",
      blob_sha(root_kt))
check("A02 PeopleScreens.kt blob sha", blob_sha(people_kt) == "4f540701fcd24eb4fc0d0ec661bd0d05b0dad377",
      blob_sha(people_kt))
check("A03 Root.kt 2401 lines", root_kt.count(b"\n") == 2401, str(root_kt.count(b"\n")))
check("A04 PeopleScreens.kt 1182 lines", people_kt.count(b"\n") == 1182, str(people_kt.count(b"\n")))

root = root_kt.decode()
people = people_kt.decode()

m = re.search(r"enum class Tab\(.*?\) \{(.*?)\n\}", root, re.S)
check("A05 Tab enum present", m is not None)
tab_cases = re.findall(r"^\s*(CHAT|PEOPLE|RADAR|MAP|WORLD|MORE)\(", m.group(1), re.M) if m else []
check("A06 Tab six cases in order", tab_cases == ["CHAT", "PEOPLE", "RADAR", "MAP", "WORLD", "MORE"],
      str(tab_cases))
labels = re.findall(r'(CHAT|PEOPLE|RADAR|MAP|WORLD|MORE)\("([^"]+)"', m.group(1)) if m else []
check("A07 Tab labels", dict(labels) == {"CHAT": "Chat", "PEOPLE": "People", "RADAR": "Radar",
                                          "MAP": "Map", "WORLD": "World", "MORE": "More"}, str(labels))

check("A08 activeContent is movableContentOf", "val activeContent = remember(host) {" in root
      and "movableContentOf { currentTab: Tab, isZen: Boolean, toggleZen: () -> Unit ->" in root)
arms = re.findall(r"Tab\.(CHAT|PEOPLE|RADAR|MAP|WORLD|MORE) -> (ChatScreen|FriendsScreen|RadarScreen|MapScreen|MoreScreen|worldViewport| \{)", root)
arm_map = dict((a, b.strip()) for a, b in arms)
check("A09 activeContent six arms", arm_map.get("CHAT") == "ChatScreen"
      and arm_map.get("PEOPLE") == "FriendsScreen" and arm_map.get("RADAR") == "RadarScreen"
      and arm_map.get("MAP") == "MapScreen" and arm_map.get("MORE") == "MoreScreen",
      str(arm_map))
check("A10 WORLD arm is worldViewport", "Tab.WORLD -> {" in root and "worldViewport(true, isZen, toggleZen)" in root)
check("A11 split cockpit breakpoint 840.dp", "availWidth >= 840.dp && splitCockpitEnabled" in root)
check("A12 keepWorldReady background world", "keepWorldReady = keepWorldInBackground && worldVisited" in root
      and "if (currentTab != Tab.WORLD && keepWorldReady)" in root)
check("A13 autopilot banner hidden on RADAR", "if (currentTab != Tab.RADAR) {" in root
      and "AutoPilotStatusBanner(" in root)

shell_arms = re.findall(r"NavChrome\.([A-Z0-9_]+) -> \w+Shell\(", root)
check("A14 shell dispatch 12 arms, no default", "when (layout.navChrome) {" in root
      and len(shell_arms) == 12 and set(shell_arms) == {
          "LCARS_SPLIT_FRAME", "TOP_PIVOT", "LEFT_RAIL", "BOTTOM_TERMINAL",
          "BOTTOM_EDITORIAL", "BOTTOM_DOCK", "ORBITAL_HUD", "COMPACT_DOCK",
          "PIP_BOY", "STARGATE_COMMAND", "LIQUID_GLASS", "M3_EXPRESSIVE"},
      str(shell_arms))
check("A14b four new-pack shells present", all(
    x in root for x in ["NavChrome.PIP_BOY -> PipBoyConsoleShell(",
                        "NavChrome.STARGATE_COMMAND -> StargateCommandShell(",
                        "NavChrome.LIQUID_GLASS -> LiquidGlassShell(",
                        "NavChrome.M3_EXPRESSIVE -> M3ExpressiveShell("]))
check("A14c isWide 680.dp on Android", "val isWide = maxWidth >= 680.dp" in root)

check("A15 tapToTeleport default true", "var tapToTeleportMode by rememberSaveable { mutableStateOf(true) }" in people)
check("A16 selected default first nearby", "nearby.firstOrNull { it.id == selectedAvatarId } ?: nearby.firstOrNull()" in people)
check("A17 hit radius 24dp", "hitRadiusPx = 24.dp.toPx()" in people)
check("A18 safeZ else 30", "val safeZ = me?.getOrNull(2) ?: 30f" in people)
check("A19 tap mode chip label", '"Tap Radar: Teleport"' in people and '"Tap Radar: Walk To"' in people)
check("A20 frame shape medium liquid/m3", "NavChrome.LIQUID_GLASS, NavChrome.M3_EXPRESSIVE -> MaterialTheme.shapes.medium" in people)
check("A21 frame surface pipboy background", "NavChrome.PIP_BOY, NavChrome.BOTTOM_TERMINAL -> cs.background" in people)
check("A22 frame border pipboy 1.5/0.78", "NavChrome.PIP_BOY -> BorderStroke(1.5.dp, primary.copy(alpha = 0.78f))" in people)
check("A23 frame border stargate 1.5/0.58", "NavChrome.STARGATE_COMMAND -> BorderStroke(1.5.dp, primary.copy(alpha = 0.58f))" in people)
check("A24 frame border liquid 1.0/0.22", "NavChrome.LIQUID_GLASS -> BorderStroke(1.dp, onSurface.copy(alpha = 0.22f))" in people)
check("A25 frame border m3 1.25/0.45", "NavChrome.M3_EXPRESSIVE -> BorderStroke(1.25.dp, primary.copy(alpha = 0.45f))" in people)
check("A26 dot halo 9 / dot 7", "drawCircle(selfHalo, 9f, p)" in people and "drawCircle(dotColor, 7f, p)" in people)
check("A27 selected ring 13 secondary 3", "radius = 13f" in people and "style = Stroke(width = 3f)" in people)
check("A28 self halo 11 / fill 7.5", "drawCircle(selfHalo, 11f, center)" in people and "drawCircle(selfFill, 7.5f, center)" in people)
check("A29 dot friend ok / muted outline / else primary", "a.id in mutedIds -> outline" in people
      and "a.id in friendIds -> okColor" in people and "else -> primary" in people)
check("A30 primary row Teleport/Offer/Request/Follow",
      all(x in people for x in ['"Teleport"', '"Offer"', '"Request"', '"Follow"'])
      and "radar_action_teleport" in people and "radar_action_follow" in people)
# (the offer message is a macOS-adapter string, not Android's —
#  it is checked in Part B (B23) against the adapter)

# ---------------------------------------------------------------- Part B
print("Part B — Swift structure")

disp = read(os.path.join(ROOT, "Linkpoint/MacRootDispatcher.swift"))
sess = read(os.path.join(ROOT, "Linkpoint/SessionView.swift"))
radar_ad = read(os.path.join(ROOT, "Linkpoint/MacRadarSessionAdapter.swift"))
mini_ad = read(os.path.join(ROOT, "Linkpoint/MinimapSessionAdapter.swift"))
hub = read(os.path.join(ROOT, "Linkpoint/MacAccountHub.swift"))
scope = read(os.path.join(ROOT, "Linkpoint/MacRadarScopeStyle.swift"))
shells = read(os.path.join(ROOT, "Linkpoint/MacDesignPackShells.swift"))
more_hub = read(os.path.join(ROOT, "Linkpoint/MacMoreHub.swift"))
layout_model = read(os.path.join(ROOT, "Linkpoint/LayoutModel.swift"))
app = read(os.path.join(ROOT, "Linkpoint/LinkpointApp.swift"))

check("B01 dispatcher struct present", "struct MacRootDispatcher: View" in disp)
check("B02 dispatcher reuses MacDesignPackTab (no new tab enum)",
      "enum MacRootTab" not in disp and "MacDesignPackTab" in disp)
check("B03 selectedTab starts .world", "@State private var selectedTab: MacDesignPackTab = .world" in disp)
check("B04 six arms in activeScreen switch",
      all(f"case .{t}:" in disp for t in ["chat", "people", "radar", "map", "world", "more"]))
check("B05 RADAR arm mounts MacRadarScreenView", "MacRadarScreenView(" in disp)
check("B06 MORE arm mounts MacMoreHubView", "MacMoreHubView(" in disp)
check("B07 shell wraps dispatcher content", "MacDesignPackShellView(" in disp
      and "content: { AnyView(dispatcherContent) }" in disp)
check("B08 isWide 680", "geo.size.width >= 680" in disp)
check("B09 legacy strip for legacy chromes", "isLegacyChrome" in disp and "MacRootTabStrip(" in disp)
check("B10 strip has six tab buttons", "ForEach(MacDesignPackTab.allCases, id: \\.self)" in disp)
check("B11 Cmd+digit tab switching", ".onKeyPress" in disp and "press.modifiers == .command" in disp
      and "MacDesignPackTab.allCases[digit - 1]" in disp)
check("B12 onKeyPress ignores everything else", "return .ignored" in disp)
check("B13 radar screen struct present", "struct MacRadarScreenView: View" in disp)
check("B14 radar screen mounts scope view", "MacRadarScopeView(" in disp)
check("B15 tapToTeleport default true", "@State private var tapToTeleportMode = true" in disp)
check("B16 tap uses resolveTap", "MacRadarMap.resolveTap(" in disp)
check("B17 safeZ else 30 via resolveTap selfZ", "selfZ: minimapAdapter.selfPosition.map { Float($0.z) }" in disp)
check("B18 selected default first nearby", "return nearby.first" in disp)
check("B19 dot radii 26/18/14 (13/9/7)", ".frame(width: 26, height: 26)" in disp
      and ".frame(width: 18, height: 18)" in disp and ".frame(width: 14, height: 14)" in disp)
check("B20 self dot 22/15 (11/7.5)", ".frame(width: 22, height: 22)" in disp
      and ".frame(width: 15, height: 15)" in disp)
check("B21 dot friend ok else primary", "avatar.isFriend ? theme.ok : theme.primary" in disp)
check("B22 primary row four buttons", all(f'Button("{b}")' in disp for b in ["Teleport", "Offer", "Request"])
      and 'Button("Follow")' in disp and 'Button("Stop")' in disp)
check("B23 offer message verbatim from adapter", 'static let offerMessage = "Here is a teleport to my location"' in disp
      and '"Here is a teleport to my location"' in radar_ad)
check("B24 buttons gated on sink", "if let sink = onRadarOutbound," in disp)
check("B25 no-session line present", "need a connected session" in disp)
check("B26 autopilot line + Stop", "autoPilotLine" in disp and '"Auto-Pilot stopped"' in disp
      or "Auto-Pilot: walking to" in disp)
check("B27 frame radius medium liquid/m3", "case .liquidGlass, .m3Expressive: return layout.cornerMedium" in disp)
check("B28 frame surface liquid 0.78", "Color(macRGB: theme.surfaceLow).opacity(0.78)" in disp)
check("B29 frame border pipboy 1.5/0.78", "case .pipBoy: return Color(macRGB: theme.primary).opacity(0.78)" in disp)
check("B30 frame border width pipboy/stargate 1.5", "case .pipBoy, .stargateCommand: return 1.5" in disp)
check("B31 radar adapter is ObservableObject", "final class MacRadarSessionAdapter: ObservableObject" in radar_ad)
check("B32 adapter @Published x3", radar_ad.count("@Published private(set) var") >= 3)
check("B33 nearbyAvatars accessor", "var nearbyAvatars: [MacMinimapNearbyAvatar] { lastFeed?.nearby ?? [] }" in mini_ad)
check("B34 yaw convention agrees (cameraBearing == -yaw deg)",
      "MinimapGeometry.cameraBearingDegrees(yawRadians: $0)" in mini_ad)
resolve_m = re.search(r"static func resolve\(_ destination: MacMoreDestination\) -> MacMoreDestinationResolution \{(.*?)\n    \}", disp, re.S)
resolve_body = resolve_m.group(1) if resolve_m else ""
check("B35 destination table 17 cases",
      len(re.findall(r"case \.(inventory|outfits|groups|gridSearch|gestures|assetUpload|controls|areaSearch|objects|parcel|sound|contacts|blocked|calendar|settings|diagnostics|developerSettings):", resolve_body)) == 17,
      f"found {len(re.findall(r'case \\.', resolve_body))} cases in resolve()")
# window ids must exist as WindowGroup ids in LinkpointApp; panel ids in the registry
win_ids = set(re.findall(r'WindowGroup\(id: "([^"]+)"', app)) | set(re.findall(r'Window\(id: "([^"]+)"', app))
for wid in ["inventory", "groups", "asset-upload", "quick-prefs", "area-search", "voice-moderation"]:
    check(f"B36 window id {wid} exists", wid in win_ids, str(sorted(win_ids)))
panel_ids = set(re.findall(r'(?:sideDef|extraDef)\(id: "([^"]+)"', layout_model))
for pid in ["outfits", "search", "animation_override", "objects", "parcel", "friends", "mute_list", "settings", "grid_console", "profile"]:
    check(f"B37 panel id {pid} in registry", pid in panel_ids, str(sorted(panel_ids)))
check("B38 SessionView mounts dispatcher", "MacRootDispatcher(" in sess)
check("B39 WORLD arm is docked root on one line",
      "MacDockedSessionRootView(store: dockedStore, panelContent: dockedPanelContent, onPackSwitch: { appearance.setLayoutKey($0) }, diagnosticsLines: { diagnosticsLines })" in sess)
check("B40 SessionView hub popover on dispatcher branch", sess.count(".popover(isPresented: $showAccountHub") == 2)
check("B41 dispatcher diagnostics sheet owned", "showDiagnosticsSheet = true" in disp
      and "MacDiagnosticsSheetView(lines: diagnosticsLines())" in disp)
check("B42 worldScreen keeps geometry + HUD toggle",
      'MacSessionWindowGeometryView(windowId: "session")' in sess and "macHudToggleRequested" in sess)
check("B43 CHAT arm is docked local chat", "MacDockedLocalChatView(adapter: localChatAdapter)" in sess)
check("B44 PEOPLE arm is groups view", "MacGroupChatView(adapter: groupChatAdapter)" in sess)
check("B45 MAP arm is minimap view", "MinimapView(adapter: minimapAdapter, account: viewModel.session?.fullName)" in sess)
check("B46 balance fallback L$ —", '"L$ —"' in sess and "paymentAdapter.balance.map" in sess)
check("B47 title fallback Linkpoint", 'minimapAdapter.regionName ?? "Linkpoint"' in sess)

for fname, src in [("MacRootDispatcher.swift", disp), ("SessionView.swift", sess),
                   ("MacRadarSessionAdapter.swift", radar_ad),
                   ("MinimapSessionAdapter.swift", mini_ad),
                   ("MacAccountHub.swift", hub)]:
    errs, depth = swift_balance(src)
    check(f"B48 swift_balance {fname}", errs == [] and depth == 0, f"{errs} depth={depth}")

# ---------------------------------------------------------------- Part C
print("Part C — pbxproj")
pbx = read(os.path.join(ROOT, "Linkpoint.xcodeproj/project.pbxproj"))
check("C01 new build file id ...167", "A1B2C3D40001000100000167 /* MacRootDispatcher.swift in Sources */" in pbx)
check("C02 new file ref id ...167", "A1B2C3D40003000300000167 /* MacRootDispatcher.swift */" in pbx)
check("C03 ...167 fileRef id in 3 places (build file + file ref + group child)",
      pbx.count("A1B2C3D40003000300000167 /* MacRootDispatcher.swift */") == 3)
check("C04 ...167 in Sources phase", pbx.count("A1B2C3D40001000100000167 /* MacRootDispatcher.swift in Sources */") == 2)
buildfiles = re.findall(r"(\w+) /\* (.+?) in Sources \*/ = \{isa = PBXBuildFile; fileRef = (\w+)", pbx)
filerefs = dict(re.findall(r"(\w+) /\* (.+?) \*/ = \{isa = PBXFileReference;", pbx))
missing = [(b, f) for b, _, f in buildfiles if f not in filerefs]
check("C05 0 missing fileRef", missing == [], str(missing[:3]))
sources = re.findall(r"(\w+) /\* (.+?) in Sources \*/,", pbx)
from collections import Counter
dup_ids = [k for k, v in Counter(i for i, _ in sources).items() if v > 1]
check("C06 Sources entries: sole duplicate build-file id is ...12E", len(dup_ids) == 1 and dup_ids[0].endswith("0000012E"),
      str(dup_ids))
check("C07 ...12E collision untouched (10 occurrences)", pbx.count("0000012E") == 10,
      str(pbx.count("0000012E")))
check("C08 MacRootDispatcher.swift file exists on disk",
      os.path.exists(os.path.join(ROOT, "Linkpoint/MacRootDispatcher.swift")))

# ---------------------------------------------------------------- Part D
print("Part D — scope negatives + V-910.1 + neighbours")
geo = read(os.path.join(ROOT, "Linkpoint/MacNavChromeGeometry.swift"))
code_only = strip_comments(disp)
for bad in ["setMovement", "forward/back", "MacWorldMovementPadModel", "joystick",
            "TODO", "FIXME", "worldViewport", "Filament"]:
    check(f"D01 no {bad} in dispatcher", bad not in code_only, f"found {bad}")
check("D02 no iOS code in dispatcher", "UIKit" not in code_only and "iOS" not in code_only)
check("D03 no base-seed touch in dispatcher", "linkpoint-base" not in code_only.lower()
      and "ViewerSession(" not in code_only)
check("D04 V-910.1 inputShape LCARS 20/10/20/10",
      "asymmetric(topLeading: 20, topTrailing: 10, bottomLeading: 20, bottomTrailing: 10)" in geo)
check("D05 V-910.1 feed shape LCARS 16/8/8/8",
      "asymmetric(topLeading: 16, topTrailing: 8, bottomLeading: 8, bottomTrailing: 8)" in geo)
check("D06 V-O2-2 doc updated for dispatcher era", "SUPERSEDED in part by" in read(os.path.join(ROOT, "docs/O2-DOCKED-SESSION-WINDOW-MACOS.md"))
      and "D-C357-4" in read(os.path.join(ROOT, "docs/O2-DOCKED-SESSION-WINDOW-MACOS.md")))
o2 = read(os.path.join(ROOT, "docs/O2-DOCKED-SESSION-WINDOW-MACOS.md"))
check("D07 docked root still has no tab strip claim kept", "the docked root itself still has no tab" in o2)
spec = read(os.path.join(ROOT, "docs/ROOT-DISPATCHER-MACOS.md"))
check("D08 spec doc exists with decisions", "D-C357-1" in spec and "D-C357-21" in spec)
check("D09 spec has destination table", "MacMoreDestinationResolution" in spec or "D-C357-15" in spec)
st = subprocess.run(["git", "-C", ROOT, "status", "--short"], capture_output=True, text=True).stdout
expected = {"Linkpoint/MacRootDispatcher.swift", "Linkpoint/SessionView.swift",
            "Linkpoint/MacRadarSessionAdapter.swift", "Linkpoint/MinimapSessionAdapter.swift",
            "Linkpoint/MacAccountHub.swift", "Linkpoint.xcodeproj/project.pbxproj",
            "docs/ROOT-DISPATCHER-MACOS.md", "docs/O2-DOCKED-SESSION-WINDOW-MACOS.md",
            "docs/MIRROR-CYCLE-357.md"}
changed = {line[3:] for line in st.splitlines() if line.strip()}
check("D10 git status only expected paths (plus untracked cycle leftovers)",
      changed <= expected | {f"docs/MIRROR-CYCLE-{n}.md" for n in
                             [134, 147, 38, 40, 41, 49, 65, 68, 79, 355, 356]}
      | {"hidden_files/"} | {f"hidden_files/c357/{f}" for f in
                             ["Root.kt", "PeopleScreens.kt", "c357-vectors.py", "c357-vectors.log"]},
      str(sorted(changed)))
base_head = subprocess.run(["git", "-C", "/home/hatch/workspace/linkpoint-repos-work/base-seed",
                            "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
base_status = subprocess.run(["git", "-C", "/home/hatch/workspace/linkpoint-repos-work/base-seed",
                              "status", "--short"], capture_output=True, text=True).stdout.strip()
check("D11 base-seed untouched by this leg (clean tree; head moved by base sessions)",
      base_status == "" and base_head.startswith("c7a163f2"),
      f"head={base_head} status={base_status!r}")

print(f"\nc357 vectors: {passed} passed, {failed} failed")
for f in failures:
    print(f"  FAIL: {f}")
sys.exit(1 if failed else 0)

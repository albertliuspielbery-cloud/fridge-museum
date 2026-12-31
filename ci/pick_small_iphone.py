"""印出一台「小 iPhone」模擬器（螢幕寬 375 pt，iPhone SE 那一級）的 UDID；沒有現成的就建一台。

截圖用（ios-shots.yml 的 device: iphone-small）：看 iPhone SE 的版面。
挑法：所有可用的 iOS runtime（新版 Xcode 會有只給某一款新機的 runtime，例如 iOS-27-2-iPhone19-4，所以不能只看
「最新的那一個」）× 它支援的 iPhone 機型，依螢幕寬（點）由窄到寬；同寬時照 PREFERRED（SE 第 3 代優先），再來是較新的
iOS。螢幕寬從機型的 profile.plist（mainScreenWidth ÷ mainScreenScale）讀，讀不到時查 KNOWN_WIDTH；都不知道的排最後
（摺疊機之類）。找不到 375 pt 的機型時，用最窄的那台並印警告。所有候選都印在紀錄裡。

Usage: python3 ci/pick_small_iphone.py   （在 macOS runner 上跑，會呼叫 xcrun simctl）
"""
import json
import os
import plistlib
import re
import subprocess
import sys

PREFERRED = ["iPhone SE (3rd generation)", "iPhone SE (2nd generation)", "iPhone 13 mini", "iPhone 12 mini"]
KNOWN_WIDTH = {
    "iPhone SE (3rd generation)": 375, "iPhone SE (2nd generation)": 375, "iPhone 13 mini": 375, "iPhone 12 mini": 375,
    "iPhone 8": 375, "iPhone 12": 390, "iPhone 12 Pro": 390, "iPhone 13": 390, "iPhone 13 Pro": 390, "iPhone 14": 390,
    "iPhone 16e": 390, "iPhone 17e": 390, "iPhone 14 Pro": 393, "iPhone 15": 393, "iPhone 15 Pro": 393, "iPhone 16": 393,
    "iPhone 16 Pro": 402, "iPhone 17": 402, "iPhone 17 Pro": 402, "iPhone 18 Pro": 402, "iPhone Air": 420,
}
TARGET_WIDTH = 375
_plist_note = []


def log(msg):
    print(msg, file=sys.stderr)


def simctl_json(*args):
    out = subprocess.run(["xcrun", "simctl", "list", *args, "-j"], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def point_width(device_type):
    base = device_type.get("bundlePath", "")
    for rel in ("Contents/Resources/profile.plist", "Contents/Resources/capabilities.plist"):
        try:
            with open(os.path.join(base, rel), "rb") as f:
                profile = plistlib.load(f)
            return round(float(profile["mainScreenWidth"]) / float(profile["mainScreenScale"]))
        except Exception as e:  # noqa: BLE001 — any problem: fall back to the table
            if not _plist_note:
                _plist_note.append(f"{device_type['name']}: {os.path.join(base, rel)}: {type(e).__name__} {e}")
    return KNOWN_WIDTH.get(device_type["name"])


def version_key(runtime):
    return tuple(int(x) for x in re.findall(r"\d+", runtime.get("version", "0")))


def main():
    runtimes = [r for r in simctl_json("runtimes")["runtimes"]
                if r.get("isAvailable", True) and r.get("platform", "iOS") == "iOS" and re.match(r"iOS \d", r.get("name", ""))]
    if not runtimes:
        sys.exit("::error::找不到可用的 iOS runtime")
    types = {t["identifier"]: t for t in simctl_json("devicetypes")["devicetypes"]}

    candidates = []
    for runtime in runtimes:
        for t in runtime.get("supportedDeviceTypes", []):
            if not t.get("name", "").startswith("iPhone"):
                continue
            t = {**t, **types.get(t["identifier"], {})}
            width = point_width(t)
            pref = PREFERRED.index(t["name"]) if t["name"] in PREFERRED else len(PREFERRED)
            # Narrowest first; then the preferred models; then the newest iOS; a generic runtime before a device-only one.
            device_only = not re.search(r"SimRuntime\.iOS-\d+-\d+$", runtime["identifier"])
            rank = (width if width else 10_000, pref, tuple(-v for v in version_key(runtime)), device_only, t["name"])
            candidates.append((rank, width, t, runtime))
    if not candidates:
        sys.exit("::error::沒有任何 runtime 支援 iPhone 機型")
    candidates.sort(key=lambda c: c[0])
    if _plist_note:
        log(f"（讀不到 profile.plist，改查已知寬度表；例：{_plist_note[0]}）")
    log("候選（窄 → 寬）：")
    for _, width, t, runtime in candidates[:40]:
        log(f"  {width or '?':>4} pt  {t['name']}  [{runtime['name']} · {runtime['identifier']}]")

    _, width, pick, runtime = candidates[0]
    if width is None or width > TARGET_WIDTH:
        log(f"::warning::沒有 375 pt 寬的 iPhone，改用最窄的 {pick['name']}（{width or '?'} pt，{runtime['name']}）")

    # An existing simulator of that model on that runtime, or a new one.
    devices = simctl_json("devices", "available")["devices"].get(runtime["identifier"], [])
    for d in devices:
        if d.get("deviceTypeIdentifier") == pick["identifier"] or d["name"] == pick["name"]:
            log(f"使用模擬器：{d['name']}（{runtime['name']} · {runtime['identifier']}，{width or '?'} pt）")
            print(d["udid"])
            return
    udid = subprocess.run(["xcrun", "simctl", "create", f"{pick['name']} (shots)", pick["identifier"], runtime["identifier"]],
                          check=True, capture_output=True, text=True).stdout.strip()
    log(f"建立模擬器：{pick['name']}（{runtime['name']} · {runtime['identifier']}，{width or '?'} pt）")
    print(udid)


if __name__ == "__main__":
    main()

"""印出一台「小 iPhone」模擬器（螢幕寬 375 pt，iPhone SE 那一級）的 UDID；沒有現成的就用最新的 iOS 版本建一台。

截圖用（ios-shots.yml 的 device: iphone-small）：看 iPhone SE 的版面。
挑法：最新的 iOS runtime 支援的 iPhone 機型裡，螢幕寬（點）最小的；同寬時照 PREFERRED 的順序（SE 第 3 代優先）。
螢幕寬從機型的 profile.plist（mainScreenWidth ÷ mainScreenScale）讀；讀不到時用下面的已知寬度。
找不到 375 pt 的機型時，用最窄的那台並印警告（例如只剩 390 pt 的 e 系列）。

Usage: python3 ci/pick_small_iphone.py   （在 macOS runner 上跑，會呼叫 xcrun simctl）
"""
import json
import os
import plistlib
import re
import subprocess
import sys

PREFERRED = ["iPhone SE (3rd generation)", "iPhone SE (2nd generation)", "iPhone 13 mini", "iPhone 12 mini"]
KNOWN_WIDTH = {name: 375 for name in PREFERRED}
TARGET_WIDTH = 375


def simctl_json(*args):
    out = subprocess.run(["xcrun", "simctl", "list", *args, "-j"], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def point_width(device_type):
    plist = os.path.join(device_type.get("bundlePath", ""), "Contents", "Resources", "profile.plist")
    try:
        with open(plist, "rb") as f:
            profile = plistlib.load(f)
        return round(float(profile["mainScreenWidth"]) / float(profile["mainScreenScale"]))
    except Exception:
        return KNOWN_WIDTH.get(device_type["name"])


def main():
    runtimes = [r for r in simctl_json("runtimes")["runtimes"]
                if r.get("isAvailable", True) and re.match(r"iOS \d", r.get("name", ""))]
    if not runtimes:
        sys.exit("::error::找不到可用的 iOS runtime")
    runtimes.sort(key=lambda r: tuple(int(x) for x in re.findall(r"\d+", r["version"])), reverse=True)
    runtime = runtimes[0]
    types = {t["identifier"]: t for t in simctl_json("devicetypes")["devicetypes"]}
    supported = [types.get(t["identifier"], t) for t in runtime.get("supportedDeviceTypes", [])
                 if t.get("productFamily", "iPhone") == "iPhone" or t["name"].startswith("iPhone")]
    supported = [t for t in supported if t["name"].startswith("iPhone")]
    if not supported:
        sys.exit(f"::error::{runtime['name']} 沒有支援的 iPhone 機型")

    def rank(t):
        width = point_width(t) or 10_000
        pref = PREFERRED.index(t["name"]) if t["name"] in PREFERRED else len(PREFERRED)
        return (width, pref, t["name"])

    supported.sort(key=rank)
    pick = supported[0]
    width = point_width(pick)
    if width is None or width > TARGET_WIDTH:
        print(f"::warning::{runtime['name']} 沒有 375 pt 寬的 iPhone，改用最窄的 {pick['name']}（{width} pt）", file=sys.stderr)

    # An existing simulator of that model on that runtime, or a new one.
    devices = simctl_json("devices", "available")["devices"].get(runtime["identifier"], [])
    for d in devices:
        if d.get("deviceTypeIdentifier") == pick["identifier"] or d["name"] == pick["name"]:
            print(f"使用模擬器：{d['name']}（{runtime['identifier']}，{width} pt）", file=sys.stderr)
            print(d["udid"])
            return
    udid = subprocess.run(["xcrun", "simctl", "create", f"{pick['name']} (shots)", pick["identifier"], runtime["identifier"]],
                          check=True, capture_output=True, text=True).stdout.strip()
    print(f"建立模擬器：{pick['name']}（{runtime['identifier']}，{width} pt）", file=sys.stderr)
    print(udid)


if __name__ == "__main__":
    main()

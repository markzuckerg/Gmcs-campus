#!/usr/bin/env python3
"""Static checks for the iOS project. Safe to run on Linux; does not compile an IPA."""

from __future__ import annotations

import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IOS = ROOT / "ios"
BUNDLE_ID = "com.gmcs.campus"

REQUIRED_INFO_KEYS = (
    "NSMicrophoneUsageDescription",
    "NSCameraUsageDescription",
    "NSPhotoLibraryUsageDescription",
    "NSPhotoLibraryAddUsageDescription",
    "NSFaceIDUsageDescription",
    "NSBluetoothAlwaysUsageDescription",
    "ITSAppUsesNonExemptEncryption",
    "UIBackgroundModes",
    "CFBundleURLTypes",
    "FirebaseAppDelegateProxyEnabled",
)


def fail(message: str) -> None:
    print(f"iOS project check failed: {message}", file=sys.stderr)
    raise SystemExit(1)


def load_plist(path: Path) -> dict:
    if not path.is_file():
        fail(f"missing {path.relative_to(ROOT)}")
    with path.open("rb") as handle:
        data = plistlib.load(handle)
    if not isinstance(data, dict):
        fail(f"{path.relative_to(ROOT)} is not a plist dictionary")
    return data


def main() -> None:
    podfile = (IOS / "Podfile").read_text(encoding="utf-8")
    if "platform :ios, '15.0'" not in podfile:
        fail("ios/Podfile must set platform :ios, '15.0'")
    if "flutter_install_all_ios_pods" not in podfile:
        fail("ios/Podfile must install Flutter pods")

    info = load_plist(IOS / "Runner" / "Info.plist")
    for key in REQUIRED_INFO_KEYS:
        if key not in info:
            fail(f"Info.plist is missing {key}")
        value = info[key]
        if isinstance(value, str) and not value.strip():
            fail(f"Info.plist {key} is empty")
    modes = info["UIBackgroundModes"]
    for mode in ("audio", "remote-notification"):
        if mode not in modes:
            fail(f"Info.plist UIBackgroundModes is missing {mode}")
    schemes = []
    for entry in info["CFBundleURLTypes"]:
        schemes.extend(entry.get("CFBundleURLSchemes", []))
    if "gmcs" not in schemes:
        fail("Info.plist is missing the gmcs URL scheme")
    if "$(FIREBASE_REVERSED_CLIENT_ID)" not in schemes:
        fail("Info.plist is missing the Firebase Auth reversed client URL scheme")

    entitlements = load_plist(IOS / "Runner" / "Runner.entitlements")
    if "aps-environment" not in entitlements:
        fail("Runner.entitlements is missing aps-environment")

    load_plist(IOS / "Runner" / "PrivacyInfo.xcprivacy")
    load_plist(IOS / "Runner" / "GoogleService-Info.plist.example")
    export_options = load_plist(IOS / "ExportOptions.plist")
    if export_options.get("method") != "app-store":
        fail("ExportOptions.plist method must be app-store")

    if (IOS / "Runner" / "GoogleService-Info.plist").exists():
        fail("ios/Runner/GoogleService-Info.plist must not be committed")

    pbx = (IOS / "Runner.xcodeproj" / "project.pbxproj").read_text(encoding="utf-8")
    if "com.gmcs.gmcsCampus" in pbx:
        fail("Xcode project still uses bundle id com.gmcs.gmcsCampus")
    if pbx.count(f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};") < 3:
        fail("Runner Debug/Release/Profile must use bundle id com.gmcs.campus")
    if "CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;" not in pbx:
        fail("Runner target is missing CODE_SIGN_ENTITLEMENTS")
    if "PrivacyInfo.xcprivacy in Resources" not in pbx:
        fail("PrivacyInfo.xcprivacy is not in the Runner resources")
    if "Copy GoogleService-Info.plist" not in pbx:
        fail("Runner target is missing the GoogleService-Info.plist copy phase")

    app_delegate = (IOS / "Runner" / "AppDelegate.swift").read_text(encoding="utf-8")
    if "registerForRemoteNotifications" not in app_delegate:
        fail("AppDelegate.swift does not register for remote notifications")

    debug_xcconfig = (IOS / "Flutter" / "Debug.xcconfig").read_text(encoding="utf-8")
    release_xcconfig = (IOS / "Flutter" / "Release.xcconfig").read_text(encoding="utf-8")
    for name, text in (("Debug.xcconfig", debug_xcconfig), ("Release.xcconfig", release_xcconfig)):
        if "Pods/Target Support Files/Pods-Runner/" not in text:
            fail(f"{name} does not include the CocoaPods xcconfig")
        if "FIREBASE_REVERSED_CLIENT_ID" not in text:
            fail(f"{name} does not define FIREBASE_REVERSED_CLIENT_ID")

    workflow = (ROOT / ".github" / "workflows" / "ci.yml").read_text(encoding="utf-8")
    if "macos-latest" not in workflow or "flutter build ios --no-codesign" not in workflow:
        fail("CI is missing the macos-latest iOS build job")

    print("iOS project static checks passed.")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Build a locally signed Release app using Command Line Tools, without Xcode.

The app has no third-party dependencies. Set ICE_SIGN_IDENTITY to a code signing
identity to keep the accessibility permission across rebuilds; the default is an
ad-hoc signature, which macOS treats as a new app after every build.
"""
import os
import pathlib
import platform
import plistlib
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build/UltraLite"
APP_NAME = "Ice Ultra Lite"


def run(*args, log=None):
    if log is None:
        subprocess.run(args, cwd=ROOT, check=True)
    else:
        with log.open("w") as stream:
            result = subprocess.run(args, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
        if result.returncode:
            print(log.read_text())
            raise subprocess.CalledProcessError(result.returncode, args)


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    target = platform.machine() + "-apple-macosx14.0"
    identity = os.environ.get("ICE_SIGN_IDENTITY", "-")

    with tempfile.TemporaryDirectory(prefix="staging-", dir=OUTPUT) as directory:
        temporary = pathlib.Path(directory)
        app = temporary / f"{APP_NAME}.app"
        contents = app / "Contents"
        for folder in ("MacOS", "Resources"):
            (contents / folder).mkdir(parents=True)

        run("xcrun", "swiftc", "-O", "-whole-module-optimization", "-parse-as-library",
            "-module-name", "Ice", "-swift-version", "5", "-target", target,
            "-Xlinker", "-dead_strip", *map(str, sorted((ROOT / "Ice").rglob("*.swift"))),
            "-o", str(contents / "MacOS/Ice"), log=OUTPUT / "compile.log")
        run("strip", "-x", str(contents / "MacOS/Ice"))

        iconset = temporary / "AppIcon.iconset"
        iconset.mkdir()
        for image in (ROOT / "Ice/Assets.xcassets/AppIcon.appiconset").glob("*.png"):
            shutil.copy2(image, iconset / image.name)
        run("iconutil", "-c", "icns", str(iconset), "-o", str(contents / "Resources/AppIcon.icns"))

        with (ROOT / "Ice/Info.plist").open("rb") as source:
            info = plistlib.load(source)
        info.update({
            "CFBundleExecutable": "Ice", "CFBundleName": APP_NAME,
            "CFBundleDisplayName": APP_NAME, "CFBundleIdentifier": "com.jordanbaird.Ice",
            "CFBundlePackageType": "APPL", "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleShortVersionString": "0.11.12", "CFBundleVersion": "1117",
            "CFBundleDevelopmentRegion": "zh-Hans", "CFBundleIconFile": "AppIcon.icns",
            "LSMinimumSystemVersion": "14.0", "LSUIElement": True,
            "LSApplicationCategoryType": "public.app-category.utilities",
            "NSHighResolutionCapable": True, "NSPrincipalClass": "NSApplication",
            "NSHumanReadableCopyright": "Copyright © 2025 Jordan Baird",
        })
        with (contents / "Info.plist").open("wb") as output:
            plistlib.dump(info, output)
        (contents / "PkgInfo").write_bytes(b"APPL????")

        run("codesign", "--force", "--sign", identity, "--timestamp=none",
            "--entitlements", str(ROOT / "Ice/Ice.entitlements"), str(app))
        run("codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app))
        run("plutil", "-lint", str(contents / "Info.plist"))

        destination = OUTPUT / app.name
        if destination.exists():
            shutil.rmtree(destination)
        shutil.move(str(app), destination)

    archive = OUTPUT / "Ice-Ultra-Lite.zip"
    if archive.exists():
        archive.unlink()
    run("ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(destination), str(archive))
    print(f"Built {target}: {destination}\nArchive: {archive}")
    print("Not notarized. Existing installed Ice was not replaced or launched.")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Makes trainer/android and trainer/ios, which are not kept in the repo.

`flutter create` writes the stock project of the pinned Flutter; this puts the
trainer's own files (native/) and the parts shared with Pab on top. Run it after
`flutter pub get` in the folder above, which also writes the translations:

    python3 trainer/prepare.py
"""

from pathlib import Path
import plistlib
import re
import shutil
import subprocess

TRAINER = Path(__file__).resolve().parent
PIP = TRAINER.parent
BUNDLE = "io.github.k6ndgwhm5m-bit.piptrainer"
LANGUAGES = sorted(p.stem.removeprefix("app_") for p in (PIP / "lib/l10n").glob("app_*.arb"))


def flutter(*args):
    subprocess.run(["flutter", *args], cwd=TRAINER, check=True)


def android():
    app = TRAINER / "android/app"
    native = TRAINER / "native/android"
    for name in ("settings.gradle.kts", "build.gradle.kts", "gradle.properties",
                 "gradle/wrapper/gradle-wrapper.properties"):
        shutil.copy(PIP / "android" / name, TRAINER / "android" / name)
    shutil.copy(PIP / "android/app/proguard-rules.pro", app)
    shutil.copy(native / "build.gradle.kts", app)
    main = app / "src/main"
    shutil.copy(native / "AndroidManifest.xml", main)
    shutil.rmtree(main / "kotlin")
    (main / "kotlin").mkdir()
    shutil.copy(native / "MainActivity.kt", main / "kotlin")
    (main / "res/xml").mkdir(exist_ok=True)
    shutil.copy(PIP / "android/app/src/main/res/xml/data_extraction_rules.xml", main / "res/xml")


def ios():
    ios = TRAINER / "ios"
    shutil.copy(PIP / "ios/Podfile", ios)
    (ios / "Runner/AppDelegate.swift").write_text("\n".join(
        p.read_text() for p in (TRAINER / "native/ios/AppDelegate.swift",
                                PIP / "ios/Runner/PoseCamera.swift",
                                PIP / "ios/Runner/VoiceBridge.swift")))

    project = ios / "Runner.xcodeproj/project.pbxproj"
    text = project.read_text()
    text, ids = re.subn(r"(PRODUCT_BUNDLE_IDENTIFIER = )[^;]*?(\.RunnerTests)?;",
                        lambda m: f'{m[1]}"{BUNDLE}{m[2] or ""}";', text)
    text, targets = re.subn(r"(IPHONEOS_DEPLOYMENT_TARGET = )[^;]*;", r"\g<1>15.0;", text)
    if not ids or not targets:
        raise SystemExit("the stock iOS project looks different from what this expects")
    project.write_text(text)

    info = ios / "Runner/Info.plist"
    plist = plistlib.loads(info.read_bytes())
    plist.update({
        "CFBundleDisplayName": "Pab Trainer",
        "CFBundleName": "Pab Trainer",
        "CFBundleLocalizations": LANGUAGES,
        "NSCameraUsageDescription":
            "Pab Trainer uses the camera to see where your joints are when you check a position or "
            "take a body test. No photo or video is taken, kept, or sent anywhere.",
        "NSMicrophoneUsageDescription":
            "Pab Trainer listens only while you are talking to your buddy. The sound is turned into "
            "text on your phone and is never kept or sent.",
        "NSSpeechRecognitionUsageDescription":
            "Pab Trainer turns what you say to your buddy into text, on your phone.",
        "NSLocalNetworkUsageDescription":
            "Pab Trainer connects to a model running on your own computer, if you choose one.",
    })
    info.write_bytes(plistlib.dumps(plist, sort_keys=False))


def main():
    for name in ("android", "ios"):
        shutil.rmtree(TRAINER / name, ignore_errors=True)
    shutil.copy(PIP / "pubspec.lock", TRAINER)
    kept = {p: p.read_bytes() for p in (TRAINER / "pubspec.yaml", TRAINER / "lib/main.dart",
                                        TRAINER / ".gitignore")}
    flutter("create", "--platforms", "android,ios", "--org", "io.github.k6ndgwhm5m_bit",
            "--project-name", "pip_trainer", "--no-pub", ".")
    for path, text in kept.items():
        path.write_bytes(text)
    android()
    ios()
    flutter("pub", "get")
    subprocess.run(["dart", "run", "flutter_launcher_icons"], cwd=TRAINER, check=True)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""
One-time native setup for SonarCast (run from the project root, Flutter installed):

    python3 tools/setup_platforms.py

It runs `flutter create` for iOS + Android if the folders are missing, then:
  * iOS: app name, permission texts (location, camera, photos) in 10 languages,
    Google Maps / Waze URL schemes, iOS 13 minimum, supported languages
  * Android: app name, permissions, <queries> for map apps & links, minSdk 23
  * app icons (flutter_launcher_icons) from assets/icon/icon.png
Safe to run more than once.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ORG = os.environ.get("APP_ORG", "com.sonarcast")
LANGS = ["en", "ar", "fr", "es", "de", "pt", "it", "ru", "ja", "ko"]

TEXTS = {
    "en": ("SonarCast uses your location to show live conditions, tides and fishing spots near you.",
           "SonarCast uses the camera so you can photograph and share your catch.",
           "SonarCast needs your photos so you can share a catch with the community."),
    "ar": ("يستخدم SonarCast موقعك لعرض الظروف المباشرة والمد والجزر وأماكن الصيد القريبة منك.",
           "يستخدم SonarCast الكاميرا لتصوير صيدك ومشاركته.",
           "يحتاج SonarCast إلى صورك لتتمكن من مشاركة صيدك مع المجتمع."),
    "fr": ("SonarCast utilise ta position pour afficher les conditions en direct, les marées et les spots proches.",
           "SonarCast utilise l'appareil photo pour photographier et partager tes prises.",
           "SonarCast a besoin de tes photos pour partager une prise avec la communauté."),
    "es": ("SonarCast usa tu ubicación para mostrar condiciones en vivo, mareas y spots de pesca cercanos.",
           "SonarCast usa la cámara para fotografiar y compartir tus capturas.",
           "SonarCast necesita tus fotos para compartir una captura con la comunidad."),
    "de": ("SonarCast nutzt deinen Standort für Live-Bedingungen, Gezeiten und Angelplätze in deiner Nähe.",
           "SonarCast nutzt die Kamera, damit du deinen Fang fotografieren und teilen kannst.",
           "SonarCast braucht Zugriff auf deine Fotos, damit du einen Fang mit der Community teilen kannst."),
    "pt": ("O SonarCast usa a tua localização para mostrar condições ao vivo, marés e spots de pesca perto de ti.",
           "O SonarCast usa a câmara para fotografares e partilhares as tuas capturas.",
           "O SonarCast precisa das tuas fotos para partilhares uma captura com a comunidade."),
    "it": ("SonarCast usa la tua posizione per mostrare condizioni live, maree e spot di pesca vicini.",
           "SonarCast usa la fotocamera per fotografare e condividere le tue catture.",
           "SonarCast ha bisogno delle tue foto per condividere una cattura con la community."),
    "ru": ("SonarCast использует ваше местоположение, чтобы показывать условия, приливы и места ловли рядом.",
           "SonarCast использует камеру, чтобы вы могли сфотографировать и показать улов.",
           "SonarCast нужен доступ к фото, чтобы вы могли поделиться уловом с сообществом."),
    "ja": ("SonarCast は現在地を使って、近くのリアルタイム状況、潮汐、釣りスポットを表示します。",
           "SonarCast はカメラを使って釣果を撮影・共有します。",
           "SonarCast は釣果をコミュニティで共有するために写真へのアクセスが必要です。"),
    "ko": ("SonarCast는 위치를 사용해 주변의 실시간 상황, 물때, 낚시 포인트를 보여줍니다.",
           "SonarCast는 조과를 촬영하고 공유하기 위해 카메라를 사용합니다.",
           "SonarCast는 조과를 커뮤니티에 공유하기 위해 사진 접근이 필요합니다."),
}


def run(cmd):
    print("$ " + " ".join(cmd))
    subprocess.run(cmd, cwd=ROOT, check=True)


def plist_set(xml: str, key: str, value_xml: str) -> str:
    pat = re.compile(r"\s*<key>%s</key>\s*<(string|array|true|false)[^>]*?(/>|>.*?</\1>)" % re.escape(key), re.S)
    xml = pat.sub("", xml)
    return xml.replace("<dict>", f"<dict>\n\t<key>{key}</key>\n\t{value_xml}", 1)


def setup_ios():
    plist = ROOT / "ios/Runner/Info.plist"
    xml = plist.read_text(encoding="utf-8")
    loc, cam, photos = TEXTS["en"]
    xml = plist_set(xml, "CFBundleDisplayName", "<string>SonarCast</string>")
    xml = plist_set(xml, "NSLocationWhenInUseUsageDescription", f"<string>{loc}</string>")
    xml = plist_set(xml, "NSCameraUsageDescription", f"<string>{cam}</string>")
    xml = plist_set(xml, "NSPhotoLibraryUsageDescription", f"<string>{photos}</string>")
    xml = plist_set(xml, "LSApplicationQueriesSchemes",
                    "<array><string>comgooglemaps</string><string>waze</string><string>https</string></array>")
    xml = plist_set(xml, "CFBundleLocalizations", "<array>" + "".join(f"<string>{l}</string>" for l in LANGS) + "</array>")
    xml = plist_set(xml, "ITSAppUsesNonExemptEncryption", "<false/>")
    plist.write_text(xml, encoding="utf-8")
    for lang in LANGS:
        d = ROOT / f"ios/Runner/{lang}.lproj"
        d.mkdir(exist_ok=True)
        loc, cam, photos = TEXTS[lang]
        q = lambda s: s.replace('"', '\\"')
        (d / "InfoPlist.strings").write_text(
            f'CFBundleDisplayName = "SonarCast";\n'
            f'NSLocationWhenInUseUsageDescription = "{q(loc)}";\n'
            f'NSCameraUsageDescription = "{q(cam)}";\n'
            f'NSPhotoLibraryUsageDescription = "{q(photos)}";\n', encoding="utf-8")
    podfile = ROOT / "ios/Podfile"
    if podfile.exists():
        pf = podfile.read_text()
        pf = re.sub(r"#?\s*platform :ios, '[\d.]+'", "platform :ios, '13.0'", pf)
        podfile.write_text(pf)
    print("✓ iOS configured (open ios/Runner.xcworkspace once to add the .lproj files to the Runner target if Xcode doesn't pick them up)")


def setup_android():
    man = ROOT / "android/app/src/main/AndroidManifest.xml"
    xml = man.read_text(encoding="utf-8")
    perms = ["android.permission.INTERNET", "android.permission.ACCESS_FINE_LOCATION",
             "android.permission.ACCESS_COARSE_LOCATION", "com.android.vending.BILLING"]
    for p in perms:
        if p not in xml:
            xml = xml.replace("<application", f'<uses-permission android:name="{p}" />\n    <application', 1)
    xml = re.sub(r'android:label="[^"]*"', 'android:label="SonarCast"', xml, count=1)
    queries = """
    <queries>
        <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="https" /></intent>
        <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="geo" /></intent>
        <package android:name="com.google.android.apps.maps" />
        <package android:name="com.waze" />
    </queries>"""
    if "com.waze" not in xml:
        if "<queries>" in xml:
            inner = queries.split("<queries>", 1)[1].rsplit("</queries>", 1)[0]
            xml = xml.replace("<queries>", "<queries>" + inner, 1)
        else:
            xml = xml.replace("</manifest>", queries + "\n</manifest>", 1)
    man.write_text(xml, encoding="utf-8")
    for name in ("build.gradle.kts", "build.gradle"):
        g = ROOT / "android/app" / name
        if g.exists():
            s = g.read_text()
            s = re.sub(r"minSdk\s*=\s*[\w.]+", "minSdk = 23", s)
            s = re.sub(r"minSdkVersion\s+[\w.]+", "minSdkVersion 23", s)
            g.write_text(s)
    print("✓ Android configured")


def main():
    if not (ROOT / "ios").exists() or not (ROOT / "android").exists():
        run(["flutter", "create", "--org", ORG, "--project-name", "sonarcast", "--platforms=ios,android", "."])
    setup_ios()
    setup_android()
    run(["flutter", "pub", "get"])
    try:
        run(["dart", "run", "flutter_launcher_icons"])
    except subprocess.CalledProcessError:
        print("! icons: run `dart run flutter_launcher_icons` manually", file=sys.stderr)
    print("\nDone. Next: flutter analyze && flutter test && flutter run")


if __name__ == "__main__":
    main()

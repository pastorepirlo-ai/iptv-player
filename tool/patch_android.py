"""`flutter create` ile uretilen Android manifestini IPTV icin duzeltir:
- INTERNET izni (release surumde varsayilan olarak yok)
- http:// (sifrelenmemis) yayinlara izin ver; IPTV adreslerinin cogu http
- uygulama adi
- allowBackup=false: Android yedegi uygulama verisini (sifreli depo dahil)
  baska cihaza tasimasin
- minSdk en az 24 (flutter_secure_storage icin)
- REQUEST_INSTALL_PACKAGES: ilk ici guncelleme APK'sini sistem kurucusuna
  verebilmek icin (kurulumu her zaman kullanici onaylar)
"""
import os
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from android_signing import patch_signing_kts  # noqa: E402

p = pathlib.Path("android/app/src/main/AndroidManifest.xml")
s = p.read_text(encoding="utf-8")

if "android.permission.INTERNET" not in s:
    s = s.replace(
        "<application",
        '<uses-permission android:name="android.permission.INTERNET"/>\n    <application',
        1,
    )
if "REQUEST_INSTALL_PACKAGES" not in s:
    s = s.replace(
        "<application",
        '<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <application',
        1,
    )
if "usesCleartextTraffic" not in s:
    s = s.replace(
        "<application",
        '<application\n        android:usesCleartextTraffic="true"',
        1,
    )
s = re.sub(r'android:label="[^"]*"', 'android:label="Dilmurod iptv"', s, count=1)

if "android:allowBackup" in s:
    s = re.sub(r'android:allowBackup="[^"]*"', 'android:allowBackup="false"', s, count=1)
else:
    s = s.replace("<application", '<application\n        android:allowBackup="false"', 1)

p.write_text(s, encoding="utf-8")
print(s)

# minSdk: Flutter'in varsayilani 24'ten kucukse 24'e cikar.
for name, old, new in (
    (
        "android/app/build.gradle.kts",
        "minSdk = flutter.minSdkVersion",
        "minSdk = maxOf(flutter.minSdkVersion, 24)",
    ),
    (
        "android/app/build.gradle",
        "minSdkVersion flutter.minSdkVersion",
        "minSdkVersion Math.max(flutter.minSdkVersion, 24)",
    ),
):
    g = pathlib.Path(name)
    if not g.exists():
        continue
    t = g.read_text(encoding="utf-8")
    if old in t:
        g.write_text(t.replace(old, new, 1), encoding="utf-8")
        print(f"minSdk yamandi: {name}")
    else:
        print(f"minSdk satiri bulunamadi: {name}")
        for line in t.splitlines():
            if "minSdk" in line:
                print("  " + line.strip())

# Kalici imza: yalnizca anahtar yolu ortamda verilmisse uygulanir. Verilmezse
# derleme eskisi gibi gecici anahtarla imzalanir.
if os.environ.get("ANDROID_KEYSTORE_PATH"):
    g = pathlib.Path("android/app/build.gradle.kts")
    if g.exists():
        patched = patch_signing_kts(g.read_text(encoding="utf-8"))
        if patched is None:
            print("UYARI: imza duzeltmesi icin beklenen satirlar bulunamadi")
            sys.exit(1)
        g.write_text(patched, encoding="utf-8")
        print("imza: kalici anahtar kullanilacak")
    else:
        print("UYARI: build.gradle.kts yok, imza duzeltilemedi")
        sys.exit(1)
else:
    print("imza: ANDROID_KEYSTORE_PATH yok, gecici (debug) anahtar kullanilacak")

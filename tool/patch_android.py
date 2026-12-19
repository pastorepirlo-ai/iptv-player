"""`flutter create` ile uretilen Android manifestini IPTV icin duzeltir:
- INTERNET izni (release surumde varsayilan olarak yok)
- http:// (sifrelenmemis) yayinlara izin ver; IPTV adreslerinin cogu http
- uygulama adi
- allowBackup=false: Android yedegi uygulama verisini (sifreli depo dahil)
  baska cihaza tasimasin
- minSdk en az 24 (flutter_secure_storage icin)
"""
import pathlib
import re

p = pathlib.Path("android/app/src/main/AndroidManifest.xml")
s = p.read_text(encoding="utf-8")

if "android.permission.INTERNET" not in s:
    s = s.replace(
        "<application",
        '<uses-permission android:name="android.permission.INTERNET"/>\n    <application',
        1,
    )
if "usesCleartextTraffic" not in s:
    s = s.replace(
        "<application",
        '<application\n        android:usesCleartextTraffic="true"',
        1,
    )
s = re.sub(r'android:label="[^"]*"', 'android:label="IPTV Oynatici"', s, count=1)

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

"""`flutter create` ile uretilen Android manifestini IPTV icin duzeltir:
- INTERNET izni (release surumde varsayilan olarak yok)
- http:// (sifrelenmemis) yayinlara izin ver; IPTV adreslerinin cogu http
- uygulama adi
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

p.write_text(s, encoding="utf-8")
print(s)

"""`flutter create` ile uretilen Android manifestini IPTV icin duzeltir:
- INTERNET izni (release surumde varsayilan olarak yok)
- http:// (sifrelenmemis) yayinlara izin ver; IPTV adreslerinin cogu http
- uygulama adi
- allowBackup=false: Android yedegi uygulama verisini (sifreli depo dahil)
  baska cihaza tasimasin
- minSdk en az 24 (flutter_secure_storage icin)
- REQUEST_INSTALL_PACKAGES: ilk ici guncelleme APK'sini sistem kurucusuna
  verebilmek icin (kurulumu her zaman kullanici onaylar)
- Android TV: leanback baslatici kategorisi, dokunmatik ekran zorunlu degil,
  TV ana ekrani afisi (tool/tv_banner.png). Telefon ve tablet ayni kalir.
- Wi-Fi kilidi: oynatirken Wi-Fi uykuya gecip yayini koparmasin diye izinler
  (WAKE_LOCK, ACCESS_WIFI_STATE) ve MainActivity'ye kucuk bir MethodChannel.
"""
import os
import pathlib
import re
import shutil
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
for perm in ("android.permission.WAKE_LOCK", "android.permission.ACCESS_WIFI_STATE"):
    if perm not in s:
        s = s.replace(
            "<application",
            f'<uses-permission android:name="{perm}"/>\n    <application',
            1,
        )
if "usesCleartextTraffic" not in s:
    s = s.replace(
        "<application",
        '<application\n        android:usesCleartextTraffic="true"',
        1,
    )
s = re.sub(r'android:label="[^"]*"', 'android:label="Dilmurod iptv"', s, count=1)

# --- Android TV ---------------------------------------------------------
# Telefonlarda yuklemeyi engellemesin: ikisi de required=false.
for feature in ("android.software.leanback", "android.hardware.touchscreen"):
    if feature not in s:
        s = s.replace(
            "<application",
            f'<uses-feature android:name="{feature}" android:required="false"/>\n    <application',
            1,
        )

# TV ana ekraninda gorunmesi icin ana etkinliginin MAIN/LAUNCHER filtresine
# LEANBACK_LAUNCHER kategorisi eklenir.
LAUNCHER = '<category android:name="android.intent.category.LAUNCHER"/>'
LEANBACK = '<category android:name="android.intent.category.LEANBACK_LAUNCHER"/>'
if "LEANBACK_LAUNCHER" not in s:
    m = re.search(r'^([ \t]*)' + re.escape(LAUNCHER), s, flags=re.M)
    if m:
        s = s.replace(
            m.group(0),
            m.group(0) + "\n" + m.group(1) + LEANBACK,
            1,
        )
    if "LEANBACK_LAUNCHER" not in s:
        print("UYARI: LAUNCHER kategorisi bulunamadi, TV baslatici eklenemedi")
        sys.exit(1)

# TV afisi (320x180 dp = 640x360 px, xhdpi). Dosya yoksa afis eklenmez; manifest
# olmayan bir kaynaga bakmasin diye ayni anda ikisi de atlanir.
banner_src = pathlib.Path(__file__).resolve().parent / "tv_banner.png"
banner_dst = pathlib.Path("android/app/src/main/res/drawable-xhdpi/tv_banner.png")
if banner_src.exists():
    banner_dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(banner_src, banner_dst)
    if "android:banner" not in s:
        s = s.replace(
            "<application",
            '<application\n        android:banner="@drawable/tv_banner"',
            1,
        )
else:
    print("UYARI: tool/tv_banner.png yok, TV afisi eklenmedi")

if "android:allowBackup" in s:
    s = re.sub(r'android:allowBackup="[^"]*"', 'android:allowBackup="false"', s, count=1)
else:
    s = s.replace("<application", '<application\n        android:allowBackup="false"', 1)

p.write_text(s, encoding="utf-8")
print(s)

# --- Wi-Fi kilidi: MainActivity'ye "com.kisisel.iptv_player/wifi" kanali eklenir.
# Dart tarafi (lib/services/wifi_lock.dart) kanal yoksa ya da hata olursa sessizce
# atlar; bu yuzden burada bulunamazsa derleme durdurulmaz, yalniz uyari yazilir.
WIFI_KT = """package {package}

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {{
    private var wifiLock: WifiManager.WifiLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kisisel.iptv_player/wifi")
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "acquire" -> result.success(acquireWifiLock())
                    "release" -> {{
                        releaseWifiLock()
                        result.success(true)
                    }}
                    else -> result.notImplemented()
                }}
            }}
    }}

    private fun acquireWifiLock(): Boolean {{
        return try {{
            if (wifiLock == null) {{
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val mode = if (android.os.Build.VERSION.SDK_INT >= 29) {{
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                }} else {{
                    @Suppress("DEPRECATION")
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }}
                val lock = wm.createWifiLock(mode, "iptv_player:playback")
                lock.setReferenceCounted(false)
                wifiLock = lock
            }}
            if (wifiLock?.isHeld == false) wifiLock?.acquire()
            true
        }} catch (e: Exception) {{
            false
        }}
    }}

    private fun releaseWifiLock() {{
        try {{
            if (wifiLock?.isHeld == true) wifiLock?.release()
        }} catch (e: Exception) {{
        }}
    }}

    override fun onDestroy() {{
        releaseWifiLock()
        super.onDestroy()
    }}
}}
"""

_main = pathlib.Path("android/app/src/main")
_acts = sorted(_main.glob("kotlin/**/MainActivity.kt")) + sorted(
    _main.glob("java/**/MainActivity.kt")
)
if not _acts:
    print("UYARI: MainActivity.kt bulunamadi, Wi-Fi kilidi eklenmedi")
else:
    _kt = _acts[0]
    _m = re.search(r"^package\s+([\w.]+)", _kt.read_text(encoding="utf-8"), flags=re.M)
    if not _m:
        print("UYARI: MainActivity.kt paket satiri yok, Wi-Fi kilidi eklenmedi")
    else:
        _kt.write_text(WIFI_KT.format(package=_m.group(1)), encoding="utf-8")
        print(f"Wi-Fi kilidi eklendi: {_kt}")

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

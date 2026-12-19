"""Android release surumunu kalici bir anahtarla imzalamak icin gradle duzeltmesi.

Neden gerekli: `flutter build apk --release` anahtar verilmezse her CI
calismasinda YENI bir gecici (debug) anahtar uretir. Android, ayni uygulamanin
farkli anahtarla imzalanmis bir surumunu mevcut kurulumun ustune kurmaz; yani
ilk ici guncelleme calismaz. Kalici anahtar kullanilirsa guncelleme calisir.

Anahtar dosyasi ve sifreleri koda YAZILMAZ; yalnizca ortam degiskenlerinden
okunur (GitHub Actions Secrets). Bu modul yalnizca gradle metnini duzeltir.
"""

SIGNING_BLOCK = '''    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("ANDROID_KEYSTORE_PATH"))
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
        }
    }

'''

OLD = 'signingConfig = signingConfigs.getByName("debug")'
NEW = 'signingConfig = signingConfigs.getByName("release")'


def patch_signing_kts(text):
    """build.gradle.kts metnini dondurur; beklenen kalip yoksa None."""
    if 'create("release")' in text:
        return text  # zaten duzeltilmis
    if OLD not in text or "    buildTypes {" not in text:
        return None
    text = text.replace("    buildTypes {", SIGNING_BLOCK + "    buildTypes {", 1)
    return text.replace(OLD, NEW, 1)

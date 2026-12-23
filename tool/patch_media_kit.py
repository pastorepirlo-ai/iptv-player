"""media_kit_video eklentisini derlemeden once duzeltir (`flutter pub get` sonrasi).

1. Windows cokmesi: goruntu boyutu degisirken (hizli kanal gecisi, tam ekran)
   Flutter cizim is parcacigi, kaydi henuz listeye eklenmemis yuzeyi istiyor;
   `textures_.at()` hata firlatiyor ve uygulama kapaniyor (0xC0000409).
   https://github.com/media-kit/media-kit/issues/1484
2. Windows ekran karti bellegi: her boyut degisiminde eski yuzey sizdiriliyor.
   https://github.com/media-kit/media-kit/issues/1485
3. Android: cizim yuzeyi yalnizca video boyutunda olabiliyor. `surfaceFit`
   alani, uygulamanin film ve dizide ekran boyutunu istemesini saglar.
4. Windows: farkli cozunurluklu ikinci filmde istenen cizim boyutu, oncekiyle
   ayniysa yok sayiliyordu (eklenti boyutu arada kendisi degistirmisti).

Beklenen kod bulunamazsa (eklenti surumu degisti) derleme DURUR: duzeltme
sessizce atlanmasin. Ikinci kez calisinca bir sey yapmaz.
"""
import json
import pathlib
import sys
from urllib.parse import unquote, urlparse
from urllib.request import url2pathname

MARK = "iptv_player duzeltmesi"


def _swap(s, old, new, count, what):
    n = s.count(old)
    if n != count:
        raise SystemExit(f"HATA: media_kit_video kodu beklenenden farkli ({what}: {n}/{count})")
    return s.replace(old, new)


def patch_video_output(s):
    s = _swap(
        s,
        "  if (texture_id_) {\n"
        "    registrar_->texture_registrar()->UnregisterTexture(\n"
        "        texture_id_, [&, id = texture_id_]() {\n",
        f"  // {MARK}: kimlik, yuzeyler degismeden once kilit altinda sifirlanir.\n"
        "  if (texture_id_) {\n"
        "    const auto previous_id = texture_id_;\n"
        "    {\n"
        "      std::lock_guard<std::mutex> lock(textures_mutex_);\n"
        "      texture_id_ = 0;\n"
        "    }\n"
        "    registrar_->texture_registrar()->UnregisterTexture(\n"
        "        previous_id, [&, id = previous_id]() {\n",
        1,
        "eski yuzey",
    )
    s = _swap(s, "        });\n    texture_id_ = 0;\n  }\n", "        });\n  }\n", 1, "sifirlama")
    s = _swap(
        s,
        "            kFlutterDesktopGpuSurfaceTypeDxgiSharedHandle, [&](auto, auto) {\n"
        "              std::lock_guard<std::mutex> lock(textures_mutex_);\n"
        "              if (texture_id_) {\n"
        "                surface_manager_->Read();\n"
        "                return textures_.at(texture_id_).get();\n"
        "              } else {\n"
        "                return (FlutterDesktopGpuSurfaceDescriptor*)nullptr;\n"
        "              }\n"
        "            }));\n",
        "            kFlutterDesktopGpuSurfaceTypeDxgiSharedHandle,\n"
        "            [&](auto, auto) -> const FlutterDesktopGpuSurfaceDescriptor* {\n"
        "              // Flutter cizim is parcaciginda calisir: hata firlatmamali.\n"
        "              try {\n"
        "                std::lock_guard<std::mutex> lock(textures_mutex_);\n"
        "                auto it = textures_.find(texture_id_);\n"
        "                if (texture_id_ == 0 || it == textures_.end()) {\n"
        "                  return nullptr;\n"
        "                }\n"
        "                surface_manager_->Read();\n"
        "                return it->second.get();\n"
        "              } catch (...) {\n"
        "                return nullptr;\n"
        "              }\n"
        "            }));\n",
        1,
        "donanim yuzeyi",
    )
    s = _swap(
        s,
        "        flutter::PixelBufferTexture([&](auto, auto) {\n"
        "          std::lock_guard<std::mutex> lock(textures_mutex_);\n"
        "          if (texture_id_) {\n"
        "            return pixel_buffer_textures_.at(texture_id_).get();\n"
        "          } else {\n"
        "            return (FlutterDesktopPixelBuffer*)nullptr;\n"
        "          }\n"
        "        }));\n",
        "        flutter::PixelBufferTexture(\n"
        "            [&](auto, auto) -> const FlutterDesktopPixelBuffer* {\n"
        "              try {\n"
        "                std::lock_guard<std::mutex> lock(textures_mutex_);\n"
        "                auto it = pixel_buffer_textures_.find(texture_id_);\n"
        "                if (texture_id_ == 0 || it == pixel_buffer_textures_.end()) {\n"
        "                  return nullptr;\n"
        "                }\n"
        "                return it->second.get();\n"
        "              } catch (...) {\n"
        "                return nullptr;\n"
        "              }\n"
        "            }));\n",
        1,
        "yazilim yuzeyi",
    )
    # Yeni kimlik, kaydi listeye eklendikten SONRA (ayni kilit altinda) yayimlanir.
    s = _swap(
        s,
        "    texture_id_ =\n"
        "        registrar_->texture_registrar()->RegisterTexture(texture_variant.get());\n"
        '    std::cout << "media_kit: VideoOutput: Create Texture: " << texture_id_\n'
        "              << std::endl;\n"
        "    std::lock_guard<std::mutex> lock(textures_mutex_);\n",
        "    const auto new_id =\n"
        "        registrar_->texture_registrar()->RegisterTexture(texture_variant.get());\n"
        '    std::cout << "media_kit: VideoOutput: Create Texture: " << new_id\n'
        "              << std::endl;\n"
        "    {\n"
        "    std::lock_guard<std::mutex> lock(textures_mutex_);\n",
        2,
        "yeni yuzey",
    )
    for name, var in (("textures_", "texture"), ("pixel_buffer_textures_", "pixel_buffer_texture")):
        head = (
            "    textures_.emplace(std::make_pair(texture_id_, std::move(texture)));\n"
            if name == "textures_"
            else "    pixel_buffer_textures_.emplace(\n"
            "        std::make_pair(texture_id_, std::move(pixel_buffer_texture)));\n"
        )
        tail = (
            "    texture_variants_.emplace(\n"
            "        std::make_pair(texture_id_, std::move(texture_variant)));\n"
        )
        s = _swap(
            s,
            head + tail,
            f"    {name}.emplace(std::make_pair(new_id, std::move({var})));\n"
            "    texture_variants_.emplace(\n"
            "        std::make_pair(new_id, std::move(texture_variant)));\n"
            "    texture_id_ = new_id;\n"
            "    }\n",
            1,
            name,
        )
    return s


def patch_angle(s):
    return _swap(
        s,
        "  GLuint t;\n"
        "  glGenTextures(1, &t);\n"
        "  glBindTexture(GL_TEXTURE_2D, t);\n"
        "  eglBindTexImage(display_, surface_, EGL_BACK_BUFFER);\n"
        "  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);\n"
        "  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);\n",
        f"  // {MARK}: yuzeyi bir GL dokusuna baglamak gereksizdi ve her boyut\n"
        "  // degisiminde eski yuzeyi bellekte tutuyordu.\n",
        1,
        "GL dokusu",
    )


def patch_android(s):
    s = _swap(
        s,
        "  /// [StreamSubscription] for listening to video [Rect].\n",
        f"  /// {MARK}: videonun (en, boy) cizilecegi yuzey boyutu [en, boy];\n"
        "  /// null donerse video kendi boyutunda cizilir.\n"
        "  List<int>? Function(int width, int height)? surfaceFit;\n\n"
        "  /// [StreamSubscription] for listening to video [Rect].\n",
        1,
        "alan",
    )
    s = _swap(s, "        final int width;\n        final int height;\n",
              "        int width;\n        int height;\n", 1, "degisken")
    # Yayimlanan 1.3.1: hesaptan hemen sonra "ayni boyut mu" denetimi gelir;
    # istenen boyut ondan once uygulanmali.
    return _swap(
        s,
        "          height = event.dw ?? 0;\n        }\n\n"
        "        final isZero = width == 0 || height == 0;\n",
        "          height = event.dw ?? 0;\n        }\n\n"
        "        final fit = surfaceFit?.call(width, height);\n"
        "        if (fit != null && fit.length == 2 && fit[0] > 1 && fit[1] > 1) {\n"
        "          width = fit[0];\n"
        "          height = fit[1];\n"
        "        }\n\n"
        "        final isZero = width == 0 || height == 0;\n",
        1,
        "boyut",
    )


def patch_native(s):
    s = _swap(
        s,
        "  /// [StreamSubscription] for listening to video [Rect].\n",
        f"  /// {MARK}: videonun (en, boy) cizilecegi boyut [en, boy]; null donerse\n"
        "  /// kendi boyutunda cizilir. Kanal gecisinde yuzey iki kez (once video, sonra\n"
        "  /// ekran boyutu) yeniden kurulmasin diye boyut burada sorulur.\n"
        "  List<int>? Function(int width, int height)? surfaceFit;\n\n"
        "  /// [StreamSubscription] for listening to video [Rect].\n",
        1,
        "alan",
    )
    s = _swap(
        s,
        "        videoParamsWidth = width;\n"
        "        videoParamsHeight = height;\n\n"
        "        await _channel.invokeMethod(\n"
        "          'VideoOutputManager.SetSize',\n"
        "          {\n"
        "            'handle': handle.toString(),\n"
        "            'width': width.toString(),\n"
        "            'height': height.toString(),\n",
        "        videoParamsWidth = width;\n"
        "        videoParamsHeight = height;\n\n"
        "        final fit = surfaceFit?.call(width, height);\n"
        "        final useFit = fit != null && fit.length == 2 && fit[0] > 1 && fit[1] > 1;\n"
        "        await _channel.invokeMethod(\n"
        "          'VideoOutputManager.SetSize',\n"
        "          {\n"
        "            'handle': handle.toString(),\n"
        "            'width': (useFit ? fit[0] : width).toString(),\n"
        "            'height': (useFit ? fit[1] : height).toString(),\n",
        1,
        "video boyutu",
    )
    return _swap(
        s,
        "    if (this.width == width && this.height == height) {\n"
        "      // No need to resize if the requested size is same as the current size.\n"
        "      return;\n"
        "    }\n",
        f"    // {MARK}: ayni boyut yeniden istenebilir; video degisince eklenti\n"
        "    // boyutu kendisi degistirir ve bu alanlar eski kalir.\n",
        1,
        "ayni boyut",
    )


FILES = {
    "windows/video_output.cc": patch_video_output,
    "windows/angle_surface_manager.cc": patch_angle,
    "lib/src/video_controller/android_video_controller/real.dart": patch_android,
    "lib/src/video_controller/native_video_controller/real.dart": patch_native,
}


def plugin_dir(config=pathlib.Path(".dart_tool/package_config.json")):
    for p in json.loads(config.read_text(encoding="utf-8"))["packages"]:
        if p["name"] == "media_kit_video":
            u = urlparse(p["rootUri"])
            if u.scheme == "file":
                return pathlib.Path(url2pathname(u.path))
            return (config.parent / unquote(p["rootUri"])).resolve()
    raise SystemExit("HATA: media_kit_video paketi bulunamadi")


def main():
    root = plugin_dir()
    out = {}
    for rel, fn in FILES.items():
        s = (root / rel).read_bytes().decode("utf-8").replace("\r\n", "\n")
        if MARK in s:
            print(f"zaten duzeltilmis: {rel}")
            continue
        out[rel] = fn(s)
    # Hepsi basarili olmadan hicbir dosya yazilmaz.
    for rel, s in out.items():
        (root / rel).write_bytes(s.encode("utf-8"))
        print(f"duzeltildi: {rel}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()

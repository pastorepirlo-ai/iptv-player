import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// Android'de oynatma sirasinda Wi-Fi'in uykuya gecip yayini koparmasini
/// engelleyen kilit (yerel taraf: tool/patch_android.py'nin yazdigi MainActivity).
/// Yalnizca Android'de calisir; yerel kod yoksa ya da hata olursa sessizce atlanir
/// ve oynatma etkilenmez. Kilit yalnizca oynatirken tutulur, durunca birakilir.
const String kWifiLockChannel = 'com.kisisel.iptv_player/wifi';

const MethodChannel _channel = MethodChannel(kWifiLockChannel);

/// [on] true: kilidi al, false: birak.
Future<void> setWifiLock(bool on) async {
  if (!Platform.isAndroid) return;
  try {
    await _channel.invokeMethod<bool>(on ? 'acquire' : 'release');
  } catch (_) {
    // Kanal yok (eski derleme) ya da kilit alinamadi: oynatma yine calisir.
  }
}

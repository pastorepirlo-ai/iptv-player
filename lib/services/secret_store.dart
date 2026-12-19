import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guvenli depo islemi basarisiz oldu. Mesaj sabittir: icinde adres, kullanici
/// adi ya da sifre bulunmaz.
class SecretStoreException implements Exception {
  const SecretStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Gizli degerlerin (sifre, sunucu adresi, anahtar) sifreli saklandigi yer.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android'de Android Keystore, Windows'ta isletim sisteminin kendi sifreleme
/// servisi uzerinden (flutter_secure_storage).
class FlutterSecretStore implements SecretStore {
  FlutterSecretStore() : _s = FlutterSecureStorage();

  final FlutterSecureStorage _s;

  @override
  Future<String?> read(String key) async {
    try {
      return await _s.read(key: key);
    } catch (_) {
      throw const SecretStoreException('Güvenli depo okunamadı');
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _s.write(key: key, value: value);
    } catch (_) {
      throw const SecretStoreException('Güvenli depoya yazılamadı');
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _s.delete(key: key);
    } catch (_) {
      throw const SecretStoreException('Güvenli depodan silinemedi');
    }
  }
}

/// Testler icin bellekte calisan depo.
class MemorySecretStore implements SecretStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

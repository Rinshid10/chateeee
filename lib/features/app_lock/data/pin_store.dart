import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Number of digits in an MPIN.
const mpinLength = 4;

/// Where the MPIN is kept on this device. One entry per signed-in user.
abstract class PinStore {
  Future<String?> read(String userId);
  Future<void> write(String userId, String value);
  Future<void> delete(String userId);
}

/// Keeps the MPIN in the platform's secure storage (Keychain / Keystore).
class SecurePinStore implements PinStore {
  const SecurePinStore();

  static const _storage = FlutterSecureStorage();

  String _key(String userId) => 'mpin_$userId';

  @override
  Future<String?> read(String userId) => _storage.read(key: _key(userId));

  @override
  Future<void> write(String userId, String value) =>
      _storage.write(key: _key(userId), value: value);

  @override
  Future<void> delete(String userId) => _storage.delete(key: _key(userId));
}

final pinStoreProvider = Provider<PinStore>((ref) => const SecurePinStore());

/// The MPIN is never stored as typed: only a salted hash is kept, in the form
/// `salt:hash`. (A 4-digit code is short, so the secure storage is what really
/// protects it; the hash just avoids keeping the digits around.)
String hashPin(String pin, {String? salt}) {
  final random = Random.secure();
  final usedSalt =
      salt ??
      base64Url.encode(List<int>.generate(16, (_) => random.nextInt(256)));
  List<int> bytes = utf8.encode('$usedSalt:$pin');
  for (var i = 0; i < 1000; i++) {
    bytes = sha256.convert(bytes).bytes;
  }
  return '$usedSalt:${base64Url.encode(bytes)}';
}

bool verifyPin(String pin, String stored) {
  final separator = stored.indexOf(':');
  if (separator <= 0) return false;
  final expected = hashPin(pin, salt: stored.substring(0, separator));

  // Compare every character so timing does not reveal a partial match.
  if (expected.length != stored.length) return false;
  var difference = 0;
  for (var i = 0; i < expected.length; i++) {
    difference |= expected.codeUnitAt(i) ^ stored.codeUnitAt(i);
  }
  return difference == 0;
}

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import '../models/vault.dart';

/// Original FLPSW v1 envelope: magic(6), salt(16), nonce(12), ciphertext, MAC(16).
/// Constants recovered from VaultCrypto and the snapshot's immutable arrays.
class VaultCrypto {
  static const magic = [70, 76, 80, 83, 87, 1];
  static final _cipher = AesGcm.with256bits();
  static final _kdf = Argon2id(
    parallelism: 2,
    memory: 19456,
    iterations: 2,
    hashLength: 32,
  );

  static Future<Uint8List> seal(Vault vault, String password) async {
    if (password.isEmpty) throw const FormatException('Password vuota');
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final nonce = List<int>.generate(12, (_) => random.nextInt(256));
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    try {
      final box = await _cipher.encrypt(
        utf8.encode(jsonEncode(vault.toJson())),
        secretKey: key,
        nonce: nonce,
      );
      return Uint8List.fromList([
        ...magic,
        ...salt,
        ...nonce,
        ...box.cipherText,
        ...box.mac.bytes,
      ]);
    } finally {
      key.destroy();
    }
  }

  static Future<Vault> open(List<int> bytes, String password) async {
    if (bytes.length < 51 ||
        !List.generate(
          magic.length,
          (i) => bytes[i] == magic[i],
        ).every((v) => v)) {
      throw const FormatException('File .flpsw non valido');
    }
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: bytes.sublist(6, 22),
    );
    try {
      final plain = await _cipher.decrypt(
        SecretBox(
          bytes.sublist(34, bytes.length - 16),
          nonce: bytes.sublist(22, 34),
          mac: Mac(bytes.sublist(bytes.length - 16)),
        ),
        secretKey: key,
      );
      try {
        return Vault.fromJson(
          jsonDecode(utf8.decode(plain)) as Map<String, dynamic>,
        );
      } finally {
        // The decoded Dart strings cannot be reliably zeroed by the VM.
        if (plain is Uint8List) plain.fillRange(0, plain.length, 0);
      }
    } on SecretBoxAuthenticationError {
      throw const FormatException('Password errata o archivio danneggiato');
    } finally {
      key.destroy();
    }
  }
}

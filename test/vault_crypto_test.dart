import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:butterflack/models/vault.dart';
import 'package:butterflack/services/vault_crypto.dart';

void main() {
  final vector =
      jsonDecode(File('test/fixtures/flpsw_v1.json').readAsStringSync())
          as Map<String, dynamic>;
  final bytes = base64Decode(vector['ciphertext_base64'] as String);
  final password = vector['password'] as String;

  test(
    'decrypts independently generated FLPSW Argon2id/AES-GCM vector',
    () async {
      final vault = await VaultCrypto.open(bytes, password);
      expect(vault.toJson(), vector['vault']);
    },
  );
  test(
    'new archives use fresh salt/nonce and preserve Unicode and custom fields',
    () async {
      final vault = Vault.fromJson(vector['vault'] as Map<String, dynamic>);
      final a = await VaultCrypto.seal(vault, password);
      final b = await VaultCrypto.seal(vault, password);
      expect(a.take(6), VaultCrypto.magic);
      expect(a.sublist(6, 22), isNot(b.sublist(6, 22)));
      expect(a.sublist(22, 34), isNot(b.sublist(22, 34)));
      expect((await VaultCrypto.open(a, password)).toJson(), vector['vault']);
      expect(
        utf8.decode(a, allowMalformed: true),
        isNot(contains('Synthetic secret')),
      );
    },
  );
  test(
    'rejects wrong password and authenticated payload modifications',
    () async {
      await expectLater(
        VaultCrypto.open(bytes, 'incorrect'),
        throwsFormatException,
      );
      for (final offset in [6, 22, 34, bytes.length - 1]) {
        final modified = List<int>.from(bytes)..[offset] ^= 1;
        await expectLater(
          VaultCrypto.open(modified, password),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'rejects truncated files and unsupported magic/version before deriving key',
    () async {
      await expectLater(
        VaultCrypto.open(bytes.sublist(0, 40), password),
        throwsFormatException,
      );
      final version = List<int>.from(bytes)..[5] = 2;
      await expectLater(
        VaultCrypto.open(version, password),
        throwsFormatException,
      );
    },
  );
}

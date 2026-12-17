#!/usr/bin/env python3
"""Independent FLPSW fixture using system libargon2 and Python cryptography.

This uses synthetic data only; it never reads the user's vaults or keyring.
Run from the repository root. Requires libargon2 and python3-cryptography.
"""
import base64
import ctypes
import ctypes.util
import json
from pathlib import Path
from cryptography.hazmat.primitives.ciphers.aead import AESGCM


def main():
    library = ctypes.CDLL(ctypes.util.find_library('argon2'))
    hash_raw = library.argon2id_hash_raw
    hash_raw.argtypes = [ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32,
                        ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p,
                        ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
    hash_raw.restype = ctypes.c_int
    password = 'Synthetic test password — àè🔒'
    password_bytes = password.encode()
    salt = bytes(range(16))
    nonce = bytes(range(12))
    key = ctypes.create_string_buffer(32)
    result = hash_raw(2, 19456, 2, password_bytes, len(password_bytes), salt, 16, key, 32)
    if result != 0:
        raise RuntimeError(f'argon2id_hash_raw failed: {result}')
    plain = {'version': 1, 'groups': [{'name': 'Personale', 'entries': [{
        'title': 'Credenziale di prova', 'username': 'test@example.invalid',
        'password': 'Synthetic secret, never a real password',
        'url': 'https://example.invalid', 'customFields': {'Note': 'Città 🔒'},
    }]}]}
    encoded = json.dumps(plain, ensure_ascii=False, separators=(',', ':')).encode()
    data = b'FLPSW\x01' + salt + nonce + AESGCM(key.raw).encrypt(nonce, encoded, None)
    vector = {'generator': 'libargon2 + cryptography.AESGCM (independent of Dart)',
              'password': password, 'key_hex': key.raw.hex(), 'vault': plain,
              'ciphertext_base64': base64.b64encode(data).decode()}
    path = Path('test/fixtures/flpsw_v1.json')
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(vector, ensure_ascii=False, indent=2) + '\n')
    print(f'Wrote independent synthetic vector: {path}')


if __name__ == '__main__':
    main()

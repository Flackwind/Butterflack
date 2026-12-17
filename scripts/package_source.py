#!/usr/bin/env python3
"""Create an uploadable source archive from an explicit, non-secret allowlist."""
from pathlib import Path
import hashlib
import zipfile


def main():
    root = Path(__file__).resolve().parent.parent
    directories = ['lib', 'test', 'linux', 'windows', 'android', 'chrome_extension',
                   'native_messaging', 'scripts', 'docs', '.github']
    exact = ['README.md', 'THIRD_PARTY_NOTICES.txt', 'pubspec.yaml', 'pubspec.lock',
             'analysis_options.yaml', '.gitignore', '.metadata', 'tools/package.json',
             'tools/package-lock.json', 'tools/import_buttercup.mjs', 'tools/create_test_vaults.mjs',
             'assets/logo.png', 'assets/app_icon.png', 'assets/tray_icon.png',
             'assets/tray_icon.svg', 'assets/tray_icon.ico', 'assets/google_oauth.example.json']
    files = [root / name for name in exact]
    forbidden_parts = {'node_modules', '.dart_tool', 'ephemeral', '.plugin_symlinks',
                       '.gradle', 'build', '__pycache__', '.cxx'}
    forbidden_names = {'local.properties', 'key.properties', 'host', 'host.exe',
                       'gradle-wrapper.jar', 'com.flpasswordmanager.bridge.installed.json'}
    for directory in directories:
        files.extend(p for p in (root / directory).rglob('*')
                     if p.is_file() and not p.is_symlink()
                     and not (set(p.relative_to(root).parts) & forbidden_parts)
                     and p.name not in forbidden_names
                     and p.suffix not in {'.jks', '.keystore', '.bcup', '.flpsw', '.bak', '.pyc'})
    output = root / 'build' / 'ButterFlack-reconstructed-source.zip'
    output.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(output, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
        for file in sorted(set(files)):
            if file.is_file():
                archive.write(file, Path('ButterFlack') / file.relative_to(root))
    sha = hashlib.sha256(output.read_bytes()).hexdigest()
    output.with_suffix('.zip.sha256').write_text(f'{sha}  {output.name}\n')
    print(f'{output}\nSHA256 {sha}\nSource files: {len(archive.namelist())}')


if __name__ == '__main__':
    main()

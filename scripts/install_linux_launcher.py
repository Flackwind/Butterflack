#!/usr/bin/env python3
"""Register a built ButterFlack bundle in the current user's application menu."""

from pathlib import Path
import os
import shutil
import sys


APPLICATION_ID = 'com.butterflack.butterflack'


def desktop_string(value):
    return str(value).replace('\\', '\\\\').replace('\n', '\\n').replace('\r', '\\r')


def desktop_exec(executable):
    value = str(executable)
    for character in ('\\', '"', '`', '$'):
        value = value.replace(character, '\\' + character)
    # Percent signs introduce field codes even inside a quoted argument.
    return desktop_string('"' + value.replace('%', '%%') + '"')


def main():
    project = Path(__file__).resolve().parent.parent
    default = project if (project / 'butterflack').is_file() else project / 'build/linux/x64/release/bundle'
    bundle = (Path(sys.argv[1]) if len(sys.argv) > 1 else default).resolve()
    executable = bundle / 'butterflack'
    icon = bundle / f'share/icons/hicolor/512x512/apps/{APPLICATION_ID}.png'
    if not executable.is_file() or not icon.is_file():
        raise SystemExit(f'Bundle incompleto: {bundle}. Compila prima con flutter build linux --release.')
    data = Path(os.environ.get('XDG_DATA_HOME', Path.home() / '.local/share'))
    applications = data / 'applications'
    icons = data / 'icons/hicolor/512x512/apps'
    applications.mkdir(parents=True, exist_ok=True)
    icons.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(icon, icons / f'{APPLICATION_ID}.png')
    launcher = applications / f'{APPLICATION_ID}.desktop'
    launcher.write_text(
        '[Desktop Entry]\n'
        'Type=Application\n'
        'Name=ButterFlack\n'
        'Comment=Gestore di password offline\n'
        f'Exec={desktop_exec(executable)}\n'
        f'Icon={APPLICATION_ID}\n'
        'Terminal=false\n'
        'Categories=Utility;Security;\n'
        'StartupNotify=true\n'
        f'StartupWMClass={APPLICATION_ID}\n',
        encoding='utf-8',
    )
    print(f'Launcher installato: {launcher}')


if __name__ == '__main__':
    main()

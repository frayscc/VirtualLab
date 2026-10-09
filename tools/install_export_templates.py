"""Install only official Windows x64 templates, after checking the archive digest."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import sys
import urllib.request
import zipfile

VERSION = '4.7.2.stable'
SHA256 = 'f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011'
URL = ('https://github.com/godotengine/godot/releases/download/4.7.2-stable/'
       'Godot_v4.7.2-stable_export_templates.tpz')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, required=True)
    args = parser.parse_args()
    if not args.archive.exists():
        args.archive.parent.mkdir(parents=True, exist_ok=True)
        urllib.request.urlretrieve(URL, args.archive)
    with args.archive.open('rb') as source:
        digest = hashlib.file_digest(source, 'sha256').hexdigest()
    if digest != SHA256:
        raise RuntimeError('Export template archive SHA256 mismatch')
    if sys.platform == 'win32':
        base = Path(os.environ['APPDATA']) / 'Godot'
    elif sys.platform == 'darwin':
        base = Path.home() / 'Library/Application Support/Godot'
    else:
        base = Path(os.environ.get('XDG_DATA_HOME', Path.home() / '.local/share')) / 'godot'
    target = base / 'export_templates' / VERSION
    with zipfile.ZipFile(args.archive) as archive:
        if archive.read('templates/version.txt').decode().strip() != VERSION:
            raise RuntimeError('Export template version mismatch')
        target.mkdir(parents=True, exist_ok=True)
        for name in ['version.txt', 'windows_release_x86_64.exe',
                     'windows_debug_x86_64.exe', 'windows_release_x86_64_console.exe',
                     'windows_debug_x86_64_console.exe']:
            with archive.open('templates/' + name) as source, (target / name).open('wb') as output:
                shutil.copyfileobj(source, output)
    print(f'Verified official SHA256; Windows x64 templates installed: {target}')


if __name__ == '__main__':
    main()

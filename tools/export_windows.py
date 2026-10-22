"""Build and verify a self-contained Windows x64 release using official Godot."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
LOGS = ROOT / 'artifacts'


def run(name, command, cwd=ROOT):
    result = subprocess.run([str(part) for part in command], cwd=cwd,
                            capture_output=True, text=True, encoding='utf-8',
                            errors='replace', timeout=300)
    log = re.sub(r'\x1b\[[0-9;]*m', '', result.stdout + '\n' + result.stderr)
    (LOGS / f'{name}.log').write_text(log, encoding='utf-8')
    if result.returncode or re.search(r'^(SCRIPT ERROR:|ERROR:|WARNING:|Parse Error:)', log, re.M):
        raise RuntimeError(f'{name} failed: {log[-4000:]}')
    print(f'PASS {name}', flush=True)
    return log


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--version', default='v0.4.3')
    parser.add_argument('--source-revision', required=True)
    args = parser.parse_args()
    godot = args.godot.resolve()
    output = args.output.resolve()
    if output == ROOT or ROOT in output.parents:
        raise RuntimeError('Output must be outside the source project')
    if not re.fullmatch(r'v[0-9]+\.[0-9]+\.[0-9]+', args.version):
        raise RuntimeError('Version must have the form vMAJOR.MINOR.PATCH')
    output.mkdir(parents=True, exist_ok=True)
    LOGS.mkdir(exist_ok=True)
    (LOGS / '.gdignore').touch()
    version = subprocess.check_output([str(godot), '--version'], text=True).strip()
    if not version.startswith('4.7.2.stable.'):
        raise RuntimeError(f'Expected Godot 4.7.2 stable, got {version}')
    run('windows_import', [godot, '--headless', '--path', ROOT, '--editor', '--import'])
    exe = output / 'VirtualLab.exe'
    run('windows_export', [godot, '--headless', '--path', ROOT,
                          '--export-release', 'Windows x64 Portable', exe])
    with exe.open('rb') as stream:
        header = stream.read(64)
        if header[:2] != b'MZ':
            raise RuntimeError('Missing executable DOS header')
        stream.seek(struct.unpack_from('<I', header, 60)[0])
        pe = stream.read(6)
    if pe != b'PE\0\0\x64\x86' or exe.stat().st_size < 1_000_000:
        raise RuntimeError('Export is not a Windows x64 PE executable')
    pack = output / 'VirtualLab.pck'
    if not pack.is_file() or pack.stat().st_size < 1_000_000:
        raise RuntimeError('Missing external resource pack')
    smoke = ROOT / 'tools/export_smoke.gd'
    log = run('windows_pack_smoke', [godot, '--headless', '--path', output,
                                   '--main-pack', pack, '--script', smoke], output)
    if 'EXPORT_SMOKE PASS' not in log:
        raise RuntimeError('Exported resource smoke test did not complete')
    native = sys.platform == 'win32'
    if native:
        # Official 4.7.2 release templates disable --path and external --script.
        # Boot the adjacent resource pack; inspect its contents separately above.
        run('windows_native_boot', [exe, '--headless',
                                    '--quit-after', '120'], output)
    info = {'version': args.version, 'source_revision': args.source_revision,
            'godot': version, 'architecture': 'x86_64', 'embedded_pck': False, 'resource_pack': 'VirtualLab.pck',
            'native_windows_headless_verified': native,
            'windows_gui_acceptance': 'pending'}
    archive_path = output / f'VirtualLab-{args.version}-windows-x64.zip'
    with zipfile.ZipFile(archive_path, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        archive.write(exe, 'VirtualLab/VirtualLab.exe')
        archive.write(pack, 'VirtualLab/VirtualLab.pck')
        archive.write(ROOT / 'docs/WINDOWS_PORTABLE_README.txt', 'VirtualLab/使用说明.txt')
        archive.writestr('VirtualLab/build-info.json', json.dumps(info, indent=2) + '\n')
        for source, target in [('licenses/Godot-LICENSE.txt', 'Godot-LICENSE.txt'),
                               ('licenses/Godot-COPYRIGHT.txt', 'Godot-COPYRIGHT.txt'),
                               ('assets/fonts/OFL.txt', 'NotoSansSC-OFL.txt'),
                               ('THIRD_PARTY.md', 'THIRD_PARTY.md')]:
            archive.write(ROOT / source, 'VirtualLab/licenses/' + target)
    sums = []
    for path in [exe, pack, archive_path]:
        with path.open('rb') as stream:
            sums.append(f'{hashlib.file_digest(stream, "sha256").hexdigest()}  {path.name}')
    (output / 'SHA256SUMS.txt').write_text('\n'.join(sums) + '\n', encoding='utf-8')
    print(json.dumps(info, indent=2))
    print(f'Portable build: {archive_path}')


if __name__ == '__main__':
    main()

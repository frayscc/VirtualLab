"""Publish a verified Windows package directly, without duplicating large Actions artifacts."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile
import xml.etree.ElementTree as ET


def validate(folder, reports, version, revision):
    if not re.fullmatch(r'v\d+\.\d+\.\d+', version) or not re.fullmatch(r'[0-9a-f]{40}', revision):
        raise ValueError('Invalid version or source revision')
    expected = {'VirtualLab.exe', 'VirtualLab.pck', f'VirtualLab-{version}-windows-x64.zip'}
    rows = (folder / 'SHA256SUMS.txt').read_text().splitlines()
    if len(rows) != 3 or {row.split()[1] for row in rows} != expected:
        raise ValueError('Unexpected package assets')
    for row in rows:
        digest, name = row.split()
        with (folder / name).open('rb') as stream:
            if hashlib.file_digest(stream, 'sha256').hexdigest() != digest:
                raise ValueError('Checksum mismatch: ' + name)
    with zipfile.ZipFile(folder / f'VirtualLab-{version}-windows-x64.zip') as archive:
        info = json.loads(archive.read('VirtualLab/build-info.json'))
        if (archive.testzip() is not None or info['version'] != version
                or info['source_revision'] != revision
                or info['native_windows_headless_verified'] is not True
                or info['embedded_pck'] is not False):
            raise ValueError('Package was not verified for this exact Windows release')
        for name in ['VirtualLab.exe', 'VirtualLab.pck']:
            if hashlib.sha256(archive.read('VirtualLab/' + name)).hexdigest() != hashlib.sha256((folder / name).read_bytes()).hexdigest():
                raise ValueError('ZIP and standalone assets differ')
    report = ET.parse(reports / 'gut.xml').getroot()
    cases = report.findall('.//testcase')
    if len(cases) < 195 or any(report.findall('.//' + kind) for kind in ['failure', 'error', 'skipped']):
        raise ValueError('Incomplete or failing GUT report')
    return len(cases), sum(int(case.get('assertions', '0')) for case in cases)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--folder', type=Path, required=True)
    parser.add_argument('--reports', type=Path, default=Path('artifacts'))
    parser.add_argument('--version', required=True)
    parser.add_argument('--source-revision', required=True)
    args = parser.parse_args()
    revision = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
    if revision != args.source_revision:
        raise ValueError('Checkout differs from the build source')
    tests, assertions = validate(args.folder, args.reports, args.version, revision)
    archive_path = args.folder / f'windows-verification-{args.version}.zip'
    with zipfile.ZipFile(archive_path, 'w', zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(args.reports.rglob('*')):
            if path.is_file() and path.suffix in ['.log', '.xml', '.json']:
                archive.write(path, path.relative_to(args.reports))
    notes = f'''VirtualLab {args.version} — Phase 4 Windows x64 课堂试用版。

本版修复多电池串联短路漏判；新增两端学生电源（DC 0–24 V / 50 Hz AC 0–220 V有效值）、四端电铃和原创敲铃声。电铃可独立检视、暂停与0.2/0.1倍慢动作，锤杆绕行和机械止挡修复穿模。新器材支持保存读取。交流采用准静态周期采样，直流表显示平均值，模型边界见docs/STUDENT_SOURCE_AND_BELL.md。

请下载完整 VirtualLab-{args.version}-windows-x64.zip，解压后保持 EXE 和 PCK 在同一目录，成套更新。完全离线，无需安装Godot或Python。保留.vlab保存/读取、撤销重做、课堂预设及选线后改接。

Windows Runner：{tests} 项GUT / {assertions} 条断言通过；导入、解析、实际EXE无界面启动和导出资源烟测通过。真实Windows鼠标/触屏、高DPI、核显性能及课堂长测仍需人工验收，见 docs/STUDENT_SOURCE_AND_BELL.md。

源码提交：{revision}
[构建记录](https://github.com/{os.environ['GITHUB_REPOSITORY']}/actions/runs/{os.environ['GITHUB_RUN_ID']})。随附验证日志ZIP、使用说明及Godot MIT / Noto OFL等许可证。
'''
    assets = [args.folder / name for name in ['VirtualLab.exe', 'VirtualLab.pck', f'VirtualLab-{args.version}-windows-x64.zip', 'SHA256SUMS.txt']]
    assets.append(archive_path)
    with tempfile.TemporaryDirectory() as temporary:
        body = Path(temporary) / 'release-notes.md'
        body.write_text(notes, encoding='utf-8')
        subprocess.run(['gh', 'release', 'create', args.version, '--target', revision,
                        '--draft', '--prerelease', '--title', f'VirtualLab {args.version} — Windows 课堂试用版',
                        '--notes-file', str(body), *map(str, assets)], check=True)
    remote = json.loads(subprocess.check_output(['gh', 'release', 'view', args.version, '--json', 'assets,targetCommitish,isDraft'], text=True))
    if remote['targetCommitish'] != revision or not remote['isDraft']:
        raise ValueError('Unexpected draft release source')
    if {asset['name']: asset['size'] for asset in remote['assets']} != {path.name: path.stat().st_size for path in assets}:
        raise ValueError('Remote release assets are incomplete')
    subprocess.run(['gh', 'release', 'edit', args.version, '--draft=false', '--prerelease'], check=True)
    print(f'Published verified {args.version} from {revision}')


if __name__ == '__main__':
    main()

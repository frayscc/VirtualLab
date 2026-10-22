#!/usr/bin/env python3
"""Offline, bounded verification. Fail on engine diagnostics, not only exit codes."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / '.agents/skills/godot'
ARTIFACTS = ROOT / 'artifacts'
ANSI = re.compile(r'\x1b\[[0-9;]*m')
DIAGNOSTIC = re.compile(r'^(?:SCRIPT ERROR:|ERROR:|WARNING:|Parse Error:)', re.M)


def run(name, command, json_result=False, timeout=120):
    started = time.monotonic()
    print(f'RUN {name} (limit {timeout}s)', flush=True)
    try:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired as error:
        # Preserve partial engine/test progress when a slow CI runner reaches its budget.
        def decode(value):
            return value.decode('utf-8', errors='replace') if isinstance(value, bytes) else (value or '')
        log = ANSI.sub('', decode(error.stdout) + '\n' + decode(error.stderr))
        (ARTIFACTS / (name + '.log')).write_text(log, encoding='utf-8')
        raise RuntimeError(f'{name} exceeded {timeout}s; see artifacts/{name}.log\n{log[-4000:]}') from error
    log = ANSI.sub('', result.stdout + '\n' + result.stderr)
    (ARTIFACTS / (name + '.log')).write_text(log, encoding='utf-8')
    if result.returncode or DIAGNOSTIC.search(log):
        raise RuntimeError(f'{name} failed; see artifacts/{name}.log\n{log[-4000:]}')
    if json_result and not json.loads(result.stdout)['ok']:
        raise RuntimeError(f'{name} reports ok=false; see artifacts/{name}.log')
    print(f'PASS {name} ({time.monotonic() - started:.1f}s)', flush=True)
    return log


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--godot', default=os.environ.get('GODOT_BIN') or shutil.which('godot'))
    args = parser.parse_args()
    godot = args.godot
    if not godot:
        local = ROOT / '.tools/bin/godot'
        godot = str(local) if local.exists() else None
    if not godot:
        parser.error('Godot missing: pass --godot /path/to/Godot-4.7.2 or set GODOT_BIN')
    godot = str(Path(godot).resolve())
    ARTIFACTS.mkdir(exist_ok=True)
    (ARTIFACTS / '.gdignore').touch()
    version = subprocess.check_output([godot, '--version'], text=True).strip()
    if not version.startswith('4.7.2.stable'):
        raise RuntimeError(f'Expected Godot 4.7.2 Stable; got {version}')
    print(version)
    run('import', [godot, '--headless', '--path', str(ROOT), '--editor', '--import', '--quit'])
    run('lint', [sys.executable, str(SKILL / 'scripts/debug/lint_project.py'), str(ROOT)], True)
    run('release_package_validation', [sys.executable, '-m', 'unittest', 'discover',
                                       '-s', 'tools/tests', '-p', 'test_publish_windows.py'])
    validator = [sys.executable, str(SKILL / 'scripts/debug/validate_project.py'), str(ROOT),
                 '--godot-bin', godot, '--warnings-as-errors']
    # GUT internals have lazy/static initialization dependencies; loading every
    # vendor file separately is not a valid plugin entry point on Linux.
    # Compile all production code/resources; GUT itself is loaded by its CLI.
    for folder in ['core', 'electricity', 'presentation', 'persistence', 'assets', 'tools']:
        run('validate_' + folder, validator + ['--project-subpath', 'res://' + folder,
                                              '--no-instantiate'], True)
    run('validate_scenes', validator + ['--project-subpath', 'res://scenes'], True)
    junit = ARTIFACTS / 'gut.xml'
    junit.unlink(missing_ok=True)
    gut_log = run('gut', [godot, '--headless', '--path', str(ROOT), '--script',
                'res://addons/gut/gut_cmdln.gd', '-gexit'], timeout=900 if sys.platform == 'win32' else 600)
    print(gut_log[-1600:], flush=True)
    root = ET.parse(junit).getroot()
    cases = root.findall('.//testcase')
    if len(cases) < 195 or root.findall('.//failure') or root.findall('.//error') or root.findall('.//skipped'):
        raise RuntimeError('GUT report is incomplete, failed, or skipped')
    electricity_cases = [case for case in cases if '/electricity/' in case.get('classname', '')]
    if len(electricity_cases) < 49 or any(int(case.get('assertions', '0')) < 1 for case in cases):
        raise RuntimeError('Electricity tests are missing or a test has no assertions')
    wiring_cases = [case for case in cases if 'test_wiring.gd' in case.get('classname', '')]
    if len(wiring_cases) < 9:
        raise RuntimeError('Phase 2 integration tests are missing')
    advanced_cases = [case for case in cases if 'test_advanced_equipment.gd' in case.get('classname', '')]
    if len(advanced_cases) < 9:
        raise RuntimeError('Phase 3 integration tests are missing')
    refinements = [case for case in cases if 'test_classroom_refinements.gd' in case.get('classname', '')]
    if len(refinements) < 5:
        raise RuntimeError('Classroom refinement integration tests are missing')
    unified = [case for case in cases if 'test_unified_input.gd' in case.get('classname', '')]
    if len(unified) < 12:
        raise RuntimeError('Unified mouse/touch input regression tests are missing')
    if len([case for case in cases if 'test_lamp_thermal.gd' in case.get('classname', '')]) < 4:
        raise RuntimeError('Steady-state electrothermal tests are missing')
    if len([case for case in cases if 'test_visual_refinements.gd' in case.get('classname', '')]) < 5:
        raise RuntimeError('Closeup geometry and live display regression tests are missing')
    for suite in ['test_extended_devices.gd', 'test_extended_classroom.gd']:
        if len([case for case in cases if suite in case.get('classname', '')]) < 6:
            raise RuntimeError(f'Extended classroom suite missing: {suite}')
    for suite, minimum in [('test_sources_and_bell.gd', 13), ('test_student_source_bell.gd', 4), ('test_experiment_document.gd', 4), ('test_fault_isolation.gd', 4), ('test_meter_readability.gd', 9), ('test_phase4_classroom.gd', 11), ('test_equipment_failure.gd', 8), ('test_wire_layout.gd', 3), ('test_performance_interaction.gd', 6)]:
        if len([case for case in cases if suite in case.get('classname', '')]) < minimum:
            raise RuntimeError(f'Performance/fault regression suite missing: {suite}')
    print(f'PASS GUT assertions: {len(cases)} tests')
    run('electricity_examples', [godot, '--headless', '--path', str(ROOT), '--script',
                               'res://tools/electricity_examples.gd'])
    run('audio_burn', [godot, '--headless', '--path', str(ROOT), '--script',
                       str(SKILL / 'scripts/core/dispatcher.gd'), 'inspect_audio',
                       json.dumps({'audio_path': 'assets/audio/lamp_burn.wav', 'format': 'text',
                                   'expect': {'not_silent': True, 'no_clipping': True,
                                              'min_duration': 0.234, 'max_duration': 0.296}})])
    for audio_name, duration in [('battery_fault', 0.7), ('meter_fault', 0.35)]:
        run('audio_' + audio_name, [godot, '--headless', '--path', str(ROOT), '--script',
            str(SKILL / 'scripts/core/dispatcher.gd'), 'inspect_audio',
            json.dumps({'audio_path': f'assets/audio/{audio_name}.wav', 'format': 'text',
                'expect': {'not_silent': True, 'no_clipping': True,
                           'min_duration': duration - 0.001, 'max_duration': duration + 0.001}})])
    run('runtime', [godot, '--headless', '--debug', '--path', str(ROOT), '--quit-after', '120'])
    print('All project automated checks passed. GUI acceptance is a separate step.')


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, subprocess.SubprocessError, OSError, ET.ParseError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)

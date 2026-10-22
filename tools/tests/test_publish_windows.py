import hashlib
import json
from pathlib import Path
import tempfile
import unittest
import zipfile
import xml.etree.ElementTree as ET
from tools.publish_windows import validate


class ReleasePackageValidation(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.folder = Path(self.temporary.name)
        self.version = 'v0.4.4'
        self.revision = 'a' * 40
        (self.folder / 'VirtualLab.exe').write_bytes(b'verified-test-executable')
        (self.folder / 'VirtualLab.pck').write_bytes(b'verified-test-resource-pack')
        self.metadata = dict(version=self.version, source_revision=self.revision,
                             native_windows_headless_verified=True, embedded_pck=False)
        self.package()
        root = ET.Element('testsuites')
        for index in range(178):
            ET.SubElement(root, 'testcase', name=str(index), assertions='2')
        ET.ElementTree(root).write(self.folder / 'gut.xml')

    def package(self):
        with zipfile.ZipFile(self.folder / f'VirtualLab-{self.version}-windows-x64.zip', 'w') as archive:
            archive.writestr('VirtualLab/build-info.json', json.dumps(self.metadata))
            for name in ['VirtualLab.exe', 'VirtualLab.pck']:
                archive.write(self.folder / name, 'VirtualLab/' + name)
        self.checksums()

    def checksums(self):
        names = ['VirtualLab.exe', 'VirtualLab.pck', f'VirtualLab-{self.version}-windows-x64.zip']
        (self.folder / 'SHA256SUMS.txt').write_text('\n'.join(
            hashlib.sha256((self.folder / name).read_bytes()).hexdigest() + '  ' + name for name in names))

    def test_exact_verified_package_passes(self):
        self.assertEqual(validate(self.folder, self.folder, self.version, self.revision), (178, 356))

    def test_rejects_changed_source(self):
        with self.assertRaises(ValueError):
            validate(self.folder, self.folder, self.version, 'b' * 40)

    def test_rejects_modified_asset(self):
        (self.folder / 'VirtualLab.pck').write_bytes(b'modified')
        with self.assertRaises(ValueError):
            validate(self.folder, self.folder, self.version, self.revision)

    def test_rejects_mismatched_zip_even_with_updated_checksums(self):
        (self.folder / 'VirtualLab.pck').write_bytes(b'modified')
        self.checksums()
        with self.assertRaises(ValueError):
            validate(self.folder, self.folder, self.version, self.revision)

    def test_rejects_unverified_native_windows_run(self):
        self.metadata['native_windows_headless_verified'] = False
        self.package()
        with self.assertRaises(ValueError):
            validate(self.folder, self.folder, self.version, self.revision)

    def test_rejects_failing_or_skipped_report(self):
        for kind in ['failure', 'error', 'skipped']:
            report = ET.parse(self.folder / 'gut.xml')
            ET.SubElement(report.getroot()[0], kind)
            report.write(self.folder / 'gut.xml')
            with self.assertRaises(ValueError):
                validate(self.folder, self.folder, self.version, self.revision)

"""Exercise the distributed Finder action without installing it."""
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest

WORKFLOW = Path(__file__).resolve().parents[1] / 'Make Grayscale Scan.workflow'


def blank_pdf():
    """One small page, with a valid cross-reference table."""
    pdf = bytearray(b'%PDF-1.4\n')
    offsets = []
    for number, body in enumerate([
        b'/Type /Catalog /Pages 2 0 R',
        b'/Type /Pages /Count 1 /Kids [3 0 R]',
        b'/Type /Page /Parent 2 0 R /MediaBox [0 0 144 72] /Resources << >>',
    ], 1):
        offsets.append(len(pdf))
        pdf.extend(b'%d 0 obj << %s >> endobj\n' % (number, body))
    xref = len(pdf)
    pdf.extend(b'xref\n0 4\n0000000000 65535 f \n')
    for offset in offsets:
        pdf.extend(b'%010d 00000 n \n' % offset)
    pdf.extend(b'trailer << /Size 4 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n' % xref)
    return bytes(pdf)


class ScanWorkflowTests(unittest.TestCase):
    def test_pdf_service_and_custom_icon(self):
        contents = WORKFLOW / 'Contents'
        service, = plistlib.loads((contents / 'Info.plist').read_bytes())['NSServices']
        self.assertEqual(service['NSMenuItem']['default'], WORKFLOW.stem)
        self.assertEqual(service['NSRequiredContext']['NSApplicationIdentifier'], 'com.apple.finder')
        self.assertEqual(service['NSSendFileTypes'], ['com.adobe.pdf'])
        meta = plistlib.loads((contents / 'document.wflow').read_bytes())['workflowMetaData']
        for key in ('inputTypeIdentifier', 'serviceInputTypeIdentifier'):
            self.assertEqual(meta[key], 'com.apple.Automator.fileSystemObject.PDF')
        icon = (contents / 'Resources/workflowCustomImage.png').read_bytes()
        self.assertEqual(meta['customImageFileData'], icon)
        self.assertEqual((contents / 'QuickLook/Thumbnail.png').read_bytes(), icon)
        self.assertTrue((contents / 'Resources/LookScanned-LICENSE.txt').is_file())

    def test_bundled_helper_handles_literal_paths_and_partial_failures(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            installed = home / 'Library/Services' / WORKFLOW.name
            shutil.copytree(WORKFLOW, installed)
            document = plistlib.loads((installed / 'Contents/document.wflow').read_bytes())
            action, = document['actions']
            params = action['action']['ActionParameters']
            self.assertEqual(params['inputMethod'], 1)

            def launch(*paths):
                return subprocess.run([params['shell'], '-c', params['COMMAND_STRING'], 'scan', *paths],
                                      env=dict(os.environ, HOME=tmp), text=True, capture_output=True,
                                      timeout=30)

            self.assertIn('Select one or more PDFs', launch().stderr)
            source = home / "O'Brien $draft `one` [2].pdf"
            source.write_bytes(blank_pdf())
            bad = home / 'Broken.pdf'
            bad.write_bytes(b'invalid')
            result = launch(bad, source)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('Saved 1 of 2 scanned copies.', result.stderr)
            self.assertIn(bad.name, result.stderr)
            first = home / f'{source.stem} - scanned.pdf'
            original_copy = first.read_bytes()
            self.assertTrue(original_copy.startswith(b'%PDF'))
            result = launch(source)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue((home / f'{source.stem} - scanned 2.pdf').is_file())
            self.assertEqual(first.read_bytes(), original_copy)
            self.assertEqual(source.read_bytes(), blank_pdf())

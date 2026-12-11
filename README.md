# scanned-quick-action

Select one or more PDFs in Finder and choose **Quick Actions → Make Grayscale Scan**. Each copy appears beside its source as `Name - scanned.pdf`. Subsequent copies receive a number. The action processes each PDF on the Mac and reports any files it couldn’t convert.

The copy is an image-based PDF. The converter renders the visible pages, including visible annotations, in their original size and order. It adds no signature, stamp, watermark, or text layer. The slight clockwise rotation can clip content at the outer edges, as in the Look Scanned preview.

## Install or remove

From the checkout or extracted ZIP, copy **Make Grayscale Scan.workflow** into `~/Library/Services/` using Finder’s Go → Go to Folder. Keep the workflow’s filename. If the action is hidden, open the installed workflow in Automator, add a blank line at the end of its shell script, and save. This registers the action with Finder. Select a PDF and check **Quick Actions → Customize** if needed. To uninstall, move this workflow out of the Services folder.

## Implementation

The workflow bundles an Apple silicon executable, its Swift source, and a rendered paper texture under `Contents/Resources/`. The converter uses PDFKit, Core Graphics, Core Image, and Image I/O. To rebuild on a Mac with Xcode Command Line Tools, open that resources directory in Terminal and run `xcrun swiftc -O Scan.swift -o grayscale-scan`.

The preset uses 150 PPI, grayscale, 1° clockwise rotation with per-page variation of ±0.5°, 0.3-pixel blur, and the upstream texture at noise 0.1. Brightness and contrast are neutral, with no yellow tint or border. The helper flattens each page to grayscale JPEG with quality 0.92. It reports password-locked, print-restricted, and unreadable PDFs individually.

Grain.png was rendered from Look Scanned Community Edition at revision `3565da992ae2355a6cd214b5339605cb935cc4b7` using its 1,000 × 1,000 noise canvas. The original MIT notice accompanies the texture. [Upstream texture](https://github.com/lookscanned/lookscanned.io/tree/3565da992ae2355a6cd214b5339605cb935cc4b7/src/utils/scan-renderer/canvas-scan) · [Look Scanned settings](https://lookscanned.io/en/scan/pdf)

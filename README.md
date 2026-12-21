# scanned-quick-action

Make a PDF look scanned from the macOS Finder. This Quick Action takes its inspiration from **Look Scanned** and brings its grayscale scan effect to the Finder’s right-click menu. All PDF processing happens on your Mac. [Look Scanned](https://lookscanned.io/) · [Look Scanned on GitHub](https://github.com/lookscanned/lookscanned.io)

## Install

The bundled helper is built for Apple silicon and targets macOS 13 or later.

1. Download and extract the [project ZIP](https://github.com/aindaco1/scanned-quick-action/archive/refs/heads/main.zip), or clone this repository.
2. In Finder, choose **Go → Go to Folder** and enter `~/Library/Services/`. Create the `Services` folder inside your user Library if needed.
3. Copy **Make Grayscale Scan.workflow** into that folder. Keep the filename so the workflow can locate its bundled helper.

If the action is missing from Finder, open the installed workflow in Automator, add a blank line at the end of its shell script, and save. Select a PDF and check **Quick Actions → Customize** if needed. To uninstall, remove the workflow from `~/Library/Services/`.

## Use

Select one or more PDFs, right-click, and choose **Quick Actions → Make Grayscale Scan**. Each scanned copy appears beside its source. For example, scanning `Invoice.pdf` creates `Invoice - scanned.pdf`. Running it again creates `Invoice - scanned 2.pdf`.

The output preserves each page’s visible dimensions, orientation, and order. It flattens text, form fields, and visible annotations into page images. The action adds no signature, stamp, or watermark. Password-locked, print-restricted, and unreadable files are reported individually so the rest of a batch can finish.

## Scan settings

The grayscale preset renders at **150 PPI** with a 1° clockwise tilt that varies by ±0.5° per page. It applies 0.3-pixel blur and paper texture at a noise setting of 0.1. Brightness and contrast are neutral, with no yellow tint or border. Each page is embedded as a grayscale JPEG at quality 0.92. As in the Look Scanned preview, the slight rotation can clip content at the outer edges. [Look Scanned settings](https://lookscanned.io/en/scan/pdf)

## Development

The workflow is ready to copy from the ZIP. To work on the source, use a Git
checkout and run `git submodule update --init` once. Both the Platform commit
and the [Finder Quick Action builder](shared/dust-wave-platform/tools/macos-quick-action/README.md)
version are pinned. The builder requires Python 3.9+ during development.

Edit [quick-action.json](quick-action.json) for the Finder settings and
`Contents/Resources/workflowCustomImage.png` for the icon. Regenerate and check
the workflow from the repository root.

```sh
./script/build_and_run.sh --build
./script/build_and_run.sh --verify
```

Commit the generated property lists and thumbnail with their inputs. Verification
runs the bundled helper on temporary PDFs and leaves Services alone. GitHub
Actions runs the same check on macOS for pull requests and pushes to `main`.

To install the checked workflow and refresh Services, use
`./script/build_and_run.sh --install`.

### Rebuild the PDF helper

The native converter uses Swift, PDFKit, Core Graphics, Core Image, and Image I/O. Run these commands from the repository root on a Mac with Xcode Command Line Tools to rebuild the helper.

```sh
cd 'Make Grayscale Scan.workflow/Contents/Resources'
xcrun swiftc -O Scan.swift -o grayscale-scan
```

## Credits

Thanks to **Look Scanned** for the original scan effect that inspired this project. The bundled `Grain.png` was generated from Look Scanned Community Edition’s 1,000 × 1,000 noise canvas at commit `3565da9`. The workflow includes the upstream MIT notice, copyright © 2022 seedgou. [Upstream texture source](https://github.com/lookscanned/lookscanned.io/tree/3565da992ae2355a6cd214b5339605cb935cc4b7/src/utils/scan-renderer/canvas-scan) · [Bundled license](Make%20Grayscale%20Scan.workflow/Contents/Resources/LookScanned-LICENSE.txt)

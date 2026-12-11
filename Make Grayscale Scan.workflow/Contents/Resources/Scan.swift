// Build in Contents/Resources with: xcrun swiftc -O Scan.swift -o grayscale-scan
// Grain.png is the Community Edition texture rendered at noise 0.1.
// Its source and MIT notice are documented in LookScanned-LICENSE.txt and the README.
import Foundation
import PDFKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Darwin

struct ScanError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

final class Scanner {
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let gray = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
    let context: CIContext
    let grain: CIImage

    init() throws {
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let texture = executable.deletingLastPathComponent().appendingPathComponent("Grain.png")
        guard let image = CIImage(contentsOf: texture) else {
            throw ScanError("The workflow’s Grain.png resource is missing or unreadable.")
        }
        grain = image
        context = CIContext(options: [.workingColorSpace: srgb, .cacheIntermediates: false])
    }

    func writePage(_ page: PDFPage, to output: CGContext) throws {
        let bounds = page.bounds(for: .cropBox).standardized
        let swapped = abs(page.rotation % 180) == 90
        let drawingSize = swapped ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        // PDFKit draws in the page’s native units. The new PDF uses points.
        var userUnit: CGPDFReal = 1
        if let dictionary = page.pageRef?.dictionary {
            var value: CGPDFReal = 1
            if CGPDFDictionaryGetNumber(dictionary, "UserUnit", &value), value > 0 { userUnit = value }
        }
        var sheet = CGRect(x: 0, y: 0, width: drawingSize.width * userUnit,
                           height: drawingSize.height * userUnit)
        let width = max(1, (sheet.width * 150 / 72).rounded())
        let height = max(1, (sheet.height * 150 / 72).rounded())
        guard !sheet.isEmpty, width.isFinite, height.isFinite, width * height <= 100_000_000 else {
            throw ScanError("The visible page size is empty or too large to render at 150 PPI.")
        }
        let pixels = CGRect(x: 0, y: 0, width: width, height: height)
        guard let bitmap = CGContext(data: nil, width: Int(width), height: Int(height),
                                     bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw ScanError("Couldn’t allocate the page bitmap.")
        }
        bitmap.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        bitmap.fill(pixels)
        bitmap.scaleBy(x: width / drawingSize.width, y: height / drawingSize.height)
        page.displaysAnnotations = true
        page.draw(with: .cropBox, to: bitmap)
        guard let raster = bitmap.makeImage() else { throw ScanError("Couldn’t render the page.") }

        // CSS grayscale uses the sRGB luminance coefficients. Work in sRGB to match it.
        let luma = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        let paper = CIImage(cgImage: raster)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": luma, "inputGVector": luma, "inputBVector": luma
            ])
            .clampedToExtent()
            .applyingGaussianBlur(sigma: 0.3)
            .cropped(to: pixels)
        let texture = grain.transformed(by: CGAffineTransform(
            scaleX: width / grain.extent.width, y: height / grain.extent.height))
        let angle = -CGFloat.random(in: 0.5...1.5) * .pi / 180
        let tilt = CGAffineTransform(translationX: width / 2, y: height / 2)
            .rotated(by: angle).translatedBy(x: -width / 2, y: -height / 2)
        let image = texture.composited(over: paper).transformed(by: tilt)
            .composited(over: CIImage(color: .white)).cropped(to: pixels)
        guard let mono = context.createCGImage(image, from: pixels, format: .L8, colorSpace: gray) else {
            throw ScanError("Couldn’t create the grayscale image.")
        }

        // A JPEG-backed CGImage lets Quartz embed the compressed grayscale page in the PDF.
        let jpeg = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ScanError("Couldn’t start the JPEG encoder.")
        }
        CGImageDestinationAddImage(encoder, mono, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(encoder), let provider = CGDataProvider(data: jpeg),
              let compressed = CGImage(jpegDataProviderSource: provider, decode: nil,
                                       shouldInterpolate: true, intent: .defaultIntent) else {
            throw ScanError("Couldn’t compress the scanned page.")
        }
        let box = Data(bytes: &sheet, count: MemoryLayout<CGRect>.size)
        output.beginPDFPage([kCGPDFContextMediaBox as String: box] as CFDictionary)
        output.draw(compressed, in: sheet)
        output.endPDFPage()
    }

    func convert(_ source: URL) throws -> URL {
        guard let document = PDFDocument(url: source) else { throw ScanError("Couldn’t open this PDF.") }
        guard !document.isLocked else { throw ScanError("This PDF requires a password.") }
        guard document.allowsPrinting else { throw ScanError("This PDF restricts printing.") }
        guard document.pageCount > 0 else { throw ScanError("This PDF contains no pages.") }

        let folder = source.deletingLastPathComponent()
        var template = Array(folder.appendingPathComponent(".grayscale-scan-XXXXXX").path.utf8CString)
        let descriptor = mkstemp(&template)
        guard descriptor >= 0 else {
            throw ScanError("Couldn’t create a file beside the original (\(String(cString: strerror(errno)))).")
        }
        close(descriptor)
        let temporary = URL(fileURLWithPath: String(cString: template))
        defer { try? FileManager.default.removeItem(at: temporary) }

        guard let output = CGContext(temporary as CFURL, mediaBox: nil,
                                     [kCGPDFContextCreator as String: "Make Grayscale Scan"] as CFDictionary) else {
            throw ScanError("Couldn’t open the output PDF for writing.")
        }
        do {
            for index in 0..<document.pageCount {
                try autoreleasepool {
                    guard let page = document.page(at: index) else {
                        throw ScanError("Couldn’t read page \(index + 1).")
                    }
                    do { try writePage(page, to: output) }
                    catch { throw ScanError("Page \(index + 1) — \(error.localizedDescription)") }
                }
            }
        } catch {
            output.closePDF()
            throw error
        }
        output.closePDF()
        guard let check = CGPDFDocument(temporary as CFURL), check.numberOfPages == document.pageCount,
              (1...check.numberOfPages).allSatisfy({ check.page(at: $0) != nil }) else {
            throw ScanError("The completed PDF failed its page check.")
        }
        let stem = source.deletingPathExtension().lastPathComponent + " - scanned"
        var copy = 1
        while true {
            let name = copy == 1 ? stem : "\(stem) \(copy)"
            let target = folder.appendingPathComponent(name).appendingPathExtension("pdf")
            // Exclusive rename also protects simultaneous runs and existing symbolic links.
            if renamex_np(temporary.path, target.path, UInt32(RENAME_EXCL)) == 0 { return target }
            let issue = errno
            guard issue == EEXIST else {
                throw ScanError("Couldn’t save the scanned copy (\(String(cString: strerror(issue)))).")
            }
            copy += 1
        }
    }
}

func report(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

do {
    let inputs = CommandLine.arguments.dropFirst()
    guard !inputs.isEmpty else { throw ScanError("Select one or more PDFs in Finder.") }
    let scanner = try Scanner()
    var failures: [String] = []
    for path in inputs {
        let file = URL(fileURLWithPath: path)
        do { _ = try autoreleasepool { try scanner.convert(file) } }
        catch { failures.append("\(file.path) — \(error.localizedDescription)") }
    }
    if !failures.isEmpty {
        throw ScanError("Saved \(inputs.count - failures.count) of \(inputs.count) scanned copies.\n" + failures.joined(separator: "\n"))
    }
} catch {
    report(error.localizedDescription)
    exit(EXIT_FAILURE)
}

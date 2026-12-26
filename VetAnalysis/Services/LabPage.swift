import UIKit
import PDFKit
import ImageIO

struct LabPage {
    let image: UIImage
    var words: [RecognizedLine] = []
    var pdf: Data? = nil
    var index = 0
    var count = 1

    static func photo(_ image: UIImage) -> LabPage {
        let size = image.size
        let ratio = min(image.scale, 3600 / max(1, max(size.width, size.height)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let target = CGSize(width: max(1, size.width * ratio), height: max(1, size.height * ratio))
        let upright = UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return LabPage(image: upright)
    }

    static func file(_ url: URL) throws -> LabPage {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var error: NSError?
        var read: Result<Data,Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { file in
            read = Result { try Data(contentsOf: file) }
        }
        if let error { throw error }
        guard let read else { throw CocoaError(.fileReadUnknown) }
        return try open(read.get(), pdf: url.pathExtension.lowercased() == "pdf")
    }

    static func open(_ data: Data, pdf: Bool = false, index: Int = 0) throws -> LabPage {
        if pdf || data.starts(with: "%PDF-".utf8) {
            guard let doc = PDFDocument(data: data), !doc.isLocked,
                  let page = doc.page(at: index), let ref = page.pageRef else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let box = ref.getBoxRect(.cropBox)
            let scale = 3000 / max(1, max(box.width, box.height))
            let rotated = page.rotation % 180 != 0
            let size = CGSize(width: (rotated ? box.height : box.width) * scale,
                              height: (rotated ? box.width : box.height) * scale)
            guard size.width >= 1, size.height >= 1 else { throw CocoaError(.fileReadCorruptFile) }
            let bounds = CGRect(origin: .zero, size: size)
            let transform = ref.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.white.setFill()
                context.fill(bounds)
                let cg = context.cgContext
                cg.translateBy(x: 0, y: size.height)
                cg.scaleBy(x: 1, y: -1)
                cg.concatenate(transform)
                cg.drawPDFPage(ref)
            }
            var words = [RecognizedLine]()
            if let text = page.string, let regex = try? NSRegularExpression(pattern: #"\S+"#) {
                let ns = text as NSString
                for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                    guard let selection = page.selection(for: m.range) else { continue }
                    let rect = selection.bounds(for: page).applying(transform).intersection(bounds)
                    guard !rect.isEmpty else { continue }
                    words.append(RecognizedLine(text: ns.substring(with: m.range),
                        rect: rect.applying(CGAffineTransform(scaleX: 1 / size.width, y: 1 / size.height))))
                }
            }
            return LabPage(image: image, words: words, pdf: data, index: index, count: doc.pageCount)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3600
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return LabPage(image: UIImage(cgImage: image))
    }
}

import AppKit
import ColorCore
import UniformTypeIdentifiers

@MainActor
extension AnalysisModel {
    // MARK: Pasting a photo

    static func canPastePhoto(from pasteboard: NSPasteboard = .general) -> Bool {
        copiedImageFile(on: pasteboard) != nil || pasteboard.availableType(from: [.png, .tiff] + otherImageTypes) != nil
    }

    private static let otherImageTypes = [UTType.jpeg, .heic].map { NSPasteboard.PasteboardType($0.identifier) }

    /// A photo copied in the Finder: its file, not the icon that comes along as image data.
    private static func copiedImageFile(on pasteboard: NSPasteboard) -> URL? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        return (pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL])?.first
    }

    /// Opens the photo on the clipboard: a copied image file as it is, copied image data (a screenshot, a picture
    /// from a browser) from memory, without writing a file.
    func pastePhoto(from pasteboard: NSPasteboard = .general) {
        if let url = Self.copiedImageFile(on: pasteboard) {
            open(url)
            return
        }
        // The compressed originals first; TIFF last, which macOS offers for nearly every picture.
        let types = Self.otherImageTypes + [.png, .tiff]
        guard let type = pasteboard.availableType(from: types), let data = pasteboard.data(forType: type) else {
            showNotice("There is no picture on the clipboard")
            return
        }
        open { try ImageLoader.load(data: data, name: "Pasted photo") }
    }
}

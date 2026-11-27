//
//  ExportFile.swift
//  Pocket Ledger
//
//  A ready-made file (CSV or JSON) that can go to the Files picker or the
//  share sheet.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ExportFile: FileDocument, Identifiable {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    let id = UUID()
    var data: Data
    var fileName: String
    var contentType: UTType

    init(data: Data, fileName: String, contentType: UTType) {
        self.data = data
        self.fileName = fileName
        self.contentType = contentType
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        fileName = configuration.file.filename ?? "Export"
        contentType = configuration.contentType
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    /// Writes the file to a temporary folder for the share sheet, under its
    /// real name so the receiving app shows it.
    func temporaryURL() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ext = contentType.preferredFilenameExtension ?? "dat"
        let url = folder.appendingPathComponent(fileName).appendingPathExtension(ext)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

/// The system share sheet for a file.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    var onComplete: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: url)
            onComplete()
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Lets a URL drive `.sheet(item:)`.
struct ShareItem: Identifiable {
    let url: URL
    var id: URL { url }
}

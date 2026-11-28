//
//  StorageService.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 5/2/26.
//

import Foundation

/// A background actor that handles file I/O and JSON serialization.
/// It creates a thread-safe boundary for writing to disk.
actor StorageService {
    
    static let shared = StorageService()
    private let fileManager = FileManager.default
    
    // MARK: - Path Helpers
    
    private func documentsDirectory() -> URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    
    private func fileURL(for filename: String) -> URL {
        documentsDirectory().appendingPathComponent(filename)
    }
    
    // MARK: - Generic JSON Saving
    
    /// Encodes any Codable object to JSON and writes it to the Documents directory.
    func save<T: Encodable>(_ object: T, to filename: String) throws {
        let url = fileURL(for: filename)
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        
        let data = try encoder.encode(object)
        
        // Write atomically to prevent data corruption
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }
    
    // MARK: - Generic JSON Loading
    
    /// Reads a file from Documents and decodes it into the requested Type.
    /// Throws a `FileError` saying whether the file is missing, couldn't be
    /// read right now, or was read but isn't valid; callers treat these very
    /// differently.
    func load<T: Decodable>(_ type: T.Type, from filename: String) throws -> T {
        let url = fileURL(for: filename)
        
        guard fileManager.fileExists(atPath: url.path) else {
            throw FileError.fileNotFound
        }
        
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw FileError.unreadable(error)
        }
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw FileError.undecodable(error)
        }
    }
    
    /// Renames a damaged file so its bytes are kept but nothing loads or
    /// overwrites it. Returns the new name.
    @discardableResult
    func setAside(filename: String) throws -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let newName = "\(filename).unreadable-\(formatter.string(from: Date()))"
        try fileManager.moveItem(at: fileURL(for: filename), to: fileURL(for: newName))
        return newName
    }
    
    /// Names of the files in Documents.
    func fileNames() -> [String] {
        (try? fileManager.contentsOfDirectory(atPath: documentsDirectory().path)) ?? []
    }
    
    // MARK: - File Deletion
    
    /// Deletes a file from the Documents directory. Silently succeeds if the file doesn't exist.
    func delete(filename: String) throws {
        let url = fileURL(for: filename)
        
        // Only attempt deletion if the file actually exists
        guard fileManager.fileExists(atPath: url.path) else { return }
        
        try fileManager.removeItem(at: url)
    }
    
    /// Returns true if a file exists in the Documents directory.
    func fileExists(filename: String) -> Bool {
        fileManager.fileExists(atPath: fileURL(for: filename).path)
    }
    
    // MARK: - Raw Data Helpers

    /// Writes raw bytes to a file in Documents, encrypted at rest.
    func saveData(_ data: Data, to filename: String) throws {
        try data.write(to: fileURL(for: filename), options: [.atomic, .completeFileProtection])
    }

    /// Reads raw bytes from a file in Documents, or nil if it doesn't exist.
    func loadData(from filename: String) throws -> Data? {
        let url = fileURL(for: filename)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url)
    }

    /// Used for importing external files (Backups/Imports)
    func readSecureData(from url: URL) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            var coordinatorError: NSError?
            var closureError: Error?
            var result: Data?

            NSFileCoordinator().coordinate(readingItemAt: url, error: &coordinatorError) { safeURL in
                do {
                    result = try Data(contentsOf: safeURL)
                } catch {
                    closureError = error
                }
            }

            if let error = closureError ?? coordinatorError {
                continuation.resume(throwing: error)
            } else {
                continuation.resume(returning: result ?? Data())
            }
        }
    }
    
    enum FileError: Error {
        /// No such file: a first launch or a brand-new book.
        case fileNotFound
        /// The file exists but can't be read now, for example because the
        /// device is locked and the file is encrypted.
        case unreadable(Error)
        /// The file was read but isn't valid: damaged, or written by a newer
        /// version of the app.
        case undecodable(Error)
    }
}

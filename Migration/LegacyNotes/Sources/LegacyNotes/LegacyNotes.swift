import Foundation
import CryptoKit

/// All input is supplied by the caller. The importer never touches preferences,
/// the iCloud container, or live app data.
public struct LegacySnapshot {
    public var preferences: [String: Any]
    /// Captured files are keyed by exact title, never resolved as user-controlled paths.
    public var documents: [String: Data]
    public var cardImages: [String: Data]

    public init(preferences: [String: Any], documents: [String: Data] = [:],
                cardImages: [String: Data] = [:]) {
        self.preferences = preferences
        self.documents = documents
        self.cardImages = cardImages
    }
}

public struct MigratedNote: Codable, Equatable {
    public let id: String
    public var title: String
    public var blocks: [Block]
    public var sourceOrder: Int
    public var listMode: Bool
    public var alphabetizeLines: Bool
    public var showsCardImage: Bool

    public struct Block: Codable, Equatable {
        /// Capturing original bytes here permits a later, separately tested decoder.
        public let kind: Kind
        public let text: String?
        public let bytes: Data?

        public enum Kind: String, Codable {
            case text, legacyRichText, cardImage, alternateCloudText, unreadableCloudDocument
        }
    }
}

public struct MigrationPreview: Equatable {
    public let notes: [MigratedNote]
    public let issues: [Issue]

    public struct Issue: Codable, Equatable {
        public let type: Kind
        public let title: String?
        public enum Kind: String, Codable {
            case missingOrMalformedIndex, duplicateIndexEntry, missingBody, invalidCloudText
            case conflictingCloudBody, malformedRichTextValue, unindexedDocument
        }
    }
}

public enum LegacyImporter {
    public static let indexKey = "M@$teR I1$7 K3yY"
    public static let separator = "%&&^AB)*971"

    /// A snapshot reports ambiguous readings rather than guessing which copy won.
    /// Stable IDs refer to the exact legacy title, not a future edited title.
    public static func preview(_ snapshot: LegacySnapshot) -> MigrationPreview {
        let p = snapshot.preferences
        var issues: [MigrationPreview.Issue] = []
        func issue(_ type: MigrationPreview.Issue.Kind, _ title: String? = nil) {
            issues.append(.init(type: type, title: title))
        }
        let index = p[indexKey] as? String
        if index == nil { issue(.missingOrMalformedIndex) }
        let titles = (index ?? "").components(separatedBy: separator).filter { !$0.isEmpty }
        let indexed = Set(titles.map(stableID))
        let extra = snapshot.documents.keys.filter { !indexed.contains(stableID($0)) }
            .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        extra.forEach { issue(.unindexedDocument, $0) }

        var seen = Set<String>()
        var notes: [MigratedNote] = []
        for title in titles + extra {
            let id = stableID(title)
            guard seen.insert(id).inserted else { issue(.duplicateIndexEntry, title); continue }
            let local = p[title] as? String
            let cloudBytes = snapshot.documents[title]
            let cloud = cloudBytes.flatMap { String(data: $0, encoding: .utf8) }
            let richKey = "ALURichText::" + title
            let rich = p[richKey] as? Data
            var blocks: [MigratedNote.Block] = []
            let body = local ?? cloud
            if let body { blocks.append(.init(kind: .text, text: body, bytes: nil)) }
            else if rich == nil { issue(.missingBody, title) }
            if let rich {
                blocks.append(.init(kind: .legacyRichText, text: nil, bytes: rich))
            } else if p[richKey] != nil {
                issue(.malformedRichTextValue, title)
            }
            if let cloudBytes {
                if cloud == nil {
                    issue(.invalidCloudText, title)
                    blocks.append(.init(kind: .unreadableCloudDocument, text: nil, bytes: cloudBytes))
                } else if let local, let cloud, !local.utf8.elementsEqual(cloud.utf8) {
                    issue(.conflictingCloudBody, title)
                    blocks.append(.init(kind: .alternateCloudText, text: cloud, bytes: cloudBytes))
                }
            }
            if let card = snapshot.cardImages[title] {
                blocks.append(.init(kind: .cardImage, text: nil, bytes: card))
            }
            let hidden = p[title + "showImageInList"] as? Bool
            notes.append(.init(id: id, title: title, blocks: blocks, sourceOrder: notes.count,
                               listMode: p[title + "listModeEnabled"] as? Bool ?? false,
                               alphabetizeLines: p[title + "alphabetizeEnabled"] as? Bool ?? false,
                               showsCardImage: !(hidden ?? false)))
        }
        return .init(notes: notes, issues: issues)
    }

    private static func stableID(_ title: String) -> String {
        SHA256.hash(data: Data(("com.nathanfennel.A2Z/legacy-title/v1\0" + title).utf8))
            .map { String(format: "%02x", $0) }.joined()
    }
}

public enum NotesArchiveError: Error, Equatable {
    case unsupportedVersion(Int)
    case duplicateIdentifier
    case verificationFailed
}

/// Versioned archive for a pilot import. This writes only an explicitly
/// supplied new file, never clobbering an older import or edited notes file.
public struct NotesArchive: Codable, Equatable {
    public let schemaVersion: Int
    public private(set) var notes: [MigratedNote]

    public init(notes: [MigratedNote] = []) {
        self.schemaVersion = 1
        self.notes = notes
    }

    /// Safe to retry. Existing IDs and user edits are never replaced.
    /// A future incremental merge can surface new legacy versions explicitly.
    @discardableResult
    public mutating func addNew(_ preview: MigrationPreview) -> Int {
        var ids = Set(notes.map(\.id))
        let added = preview.notes.filter { ids.insert($0.id).inserted }
        notes.append(contentsOf: added)
        return added.count
    }

    public static func read(from url: URL) throws -> Self {
        let result = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard result.schemaVersion == 1 else { throw NotesArchiveError.unsupportedVersion(result.schemaVersion) }
        guard Set(result.notes.map(\.id)).count == result.notes.count else {
            throw NotesArchiveError.duplicateIdentifier
        }
        return result
    }

    /// Write verified bytes to a temporary file beside the destination, then
    /// atomically publish a new file without replacing an existing entry.
    public func writeNew(to destination: URL) throws {
        let fm = FileManager.default
        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".a2z-" + UUID().uuidString)
        defer { try? fm.removeItem(at: staging) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(self).write(to: staging, options: [.withoutOverwriting])
        guard try Self.read(from: staging) == self else { throw NotesArchiveError.verificationFailed }
        // POSIX link is atomic and refuses an occupied destination, including
        // a racing migration or symlink. Both paths are on the same volume.
        try fm.linkItem(at: staging, to: destination)
    }
}

// A recovery copy, distinct from the normalized migration archive. It preserves
// the app's complete local preference domain even when its note index is not
// decodable, without enumerating global defaults or any external container.
// The caller supplies the domain; this codec never reads live data.
public enum LegacyPreferencesBackup {
    public static let schemaVersion = 1

    public enum BackupError: Error, Equatable {
        case wrongSchema, wrongApplication, malformedDomain
    }

    public static func encode(domain: [String: Any], bundleIdentifier: String) throws -> Data {
        guard !bundleIdentifier.isEmpty else { throw BackupError.wrongApplication }
        let wrapper: [String: Any] = [
            "schemaVersion": schemaVersion,
            "sourceBundleIdentifier": bundleIdentifier,
            "localPreferences": domain
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: wrapper, format: .binary, options: 0)
        // Do not hand a recovery file to the user if the codec changed the data.
        let restored = try decode(data, expectedBundleIdentifier: bundleIdentifier)
        guard NSDictionary(dictionary: domain).isEqual(to: restored) else { throw BackupError.malformedDomain }
        return data
    }

    public static func decode(_ data: Data, expectedBundleIdentifier: String) throws -> [String: Any] {
        let decoded = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let wrapper = decoded as? [String: Any], wrapper["schemaVersion"] as? Int == schemaVersion else {
            throw BackupError.wrongSchema
        }
        guard !expectedBundleIdentifier.isEmpty,
              wrapper["sourceBundleIdentifier"] as? String == expectedBundleIdentifier else {
            throw BackupError.wrongApplication
        }
        guard let domain = wrapper["localPreferences"] as? [String: Any] else { throw BackupError.malformedDomain }
        return domain
    }
}

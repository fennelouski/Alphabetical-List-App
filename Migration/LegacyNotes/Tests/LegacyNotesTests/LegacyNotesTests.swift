import Foundation
import XCTest
@testable import LegacyNotes

final class LegacyNotesTests: XCTestCase {
    let index = LegacyImporter.indexKey
    let separator = LegacyImporter.separator

    func testReadsOrderedLegacyIndexAndPreservesUnicodeEmptyNotesAndFlags() {
        let title = "Café 👩🏽‍🍳"
        let body = "Één. 日本語\n“Ready?”"
        let data = LegacySnapshot(preferences: [
            index: "\(title)\(separator)Alpha\(separator)", title: body, "Alpha": "",
            title + "listModeEnabled": true, title + "alphabetizeEnabled": true,
            title + "showImageInList": true,
        ])
        let result = LegacyImporter.preview(data)
        XCTAssertTrue(result.issues.isEmpty)
        XCTAssertEqual(result.notes.map(\.title), [title, "Alpha"])
        XCTAssertEqual(result.notes.map(\.sourceOrder), [0, 1])
        XCTAssertEqual(result.notes[0].blocks[0].text, body)
        XCTAssertEqual(result.notes[1].blocks[0].text, "")
        XCTAssertTrue(result.notes[0].listMode)
        XCTAssertTrue(result.notes[0].alphabetizeLines)
        XCTAssertFalse(result.notes[0].showsCardImage)
        XCTAssertTrue(result.notes[1].showsCardImage)
    }

    func testKeepsExactRichTextAndPicturesWithoutReadingTheyAreTrusted() {
        let rich = Data([0, 32, 80, 255])
        let image = Data([137, 80, 78, 71, 0, 3])
        let result = LegacyImporter.preview(.init(preferences: [
            index: "Sketch", "Sketch": "A", "ALURichText::Sketch": rich,
        ], cardImages: ["Sketch": image]))
        XCTAssertEqual(result.notes[0].blocks.map(\.kind), [.text, .legacyRichText, .cardImage])
        XCTAssertEqual(result.notes[0].blocks[1].bytes, rich)
        XCTAssertEqual(result.notes[0].blocks[2].bytes, image)
    }

    func testDoesNotDiscardLocalCloudConflictOrInvalidBytes() {
        let invalid = Data([0xff, 0xc3])
        let result = LegacyImporter.preview(.init(
            preferences: [index: "Conflict\(separator)Damaged", "Conflict": "Local", "Damaged": "Safe"],
            documents: ["Conflict": Data("Remote 🙂".utf8), "Damaged": invalid]
        ))
        XCTAssertEqual(result.issues.map(\.type), [.conflictingCloudBody, .invalidCloudText])
        XCTAssertEqual(result.notes[0].blocks[0].text, "Local")
        XCTAssertEqual(result.notes[0].blocks[1].text, "Remote 🙂")
        XCTAssertEqual(result.notes[1].blocks[0].text, "Safe")
        XCTAssertEqual(result.notes[1].blocks[1].bytes, invalid)
    }

    func testDiscoversUnindexedCloudNotesAndReportsImpossibleToReadRows() {
        let result = LegacyImporter.preview(.init(
            preferences: [index: "A\(separator)A\(separator)Missing",
                          "A": "Hello", "ALURichText::Missing": "not bytes"],
            documents: ["New": Data("Cloud".utf8)]
        ))
        XCTAssertEqual(result.notes.map(\.title), ["A", "Missing", "New"])
        XCTAssertTrue(result.notes[1].blocks.isEmpty)
        XCTAssertEqual(result.notes[2].blocks[0].text, "Cloud")
        XCTAssertEqual(result.issues.map(\.type),
                       [.unindexedDocument, .duplicateIndexEntry, .missingBody, .malformedRichTextValue])
    }

    func testStableIDsDoNotCollapseCaseAndRetryPreservesEdits() {
        let result = LegacyImporter.preview(.init(preferences: [
            index: "Note\(separator)note", "Note": "One", "note": "Two",
        ]))
        XCTAssertEqual(Set(result.notes.map(\.id)).count, 2)
        var edited = result.notes[0]
        edited.title = "Renamed"
        var archive = NotesArchive(notes: [edited])
        XCTAssertEqual(archive.addNew(result), 1)
        XCTAssertEqual(archive.addNew(result), 0)
        XCTAssertEqual(archive.notes.map(\.title), ["Renamed", "note"])
    }

    func testReadsCloudWhenIndexIsMissingAndLeavesMissingSnapshotUntouched() {
        let result = LegacyImporter.preview(.init(
            preferences: [index: 17], documents: ["Cloud only": Data("🌈".utf8)]
        ))
        XCTAssertEqual(result.issues.map(\.type), [.missingOrMalformedIndex, .unindexedDocument])
        XCTAssertEqual(result.notes[0].blocks[0].text, "🌈")
    }

    func testArchiveRoundTripsAndCannotOverwriteAnExistingDestination() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("notes.a2z")
        let result = LegacyImporter.preview(.init(preferences: [
            index: "保存", "保存": "🙂", "ALURichText::保存": Data([1, 3, 5]),
        ]))
        let archive = NotesArchive(notes: result.notes)
        try archive.writeNew(to: url)
        XCTAssertEqual(try NotesArchive.read(from: url), archive)
        let bytes = try Data(contentsOf: url)
        XCTAssertThrowsError(try NotesArchive().writeNew(to: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["notes.a2z"])
    }

    func testInvalidArchivesAreRejectedBeforePublish() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("notes.a2z")
        let note = try XCTUnwrap(LegacyImporter.preview(.init(
            preferences: [index: "A", "A": "B"])).notes.first)
        XCTAssertThrowsError(try NotesArchive(notes: [note, note]).writeNew(to: url)) {
            XCTAssertEqual($0 as? NotesArchiveError, .duplicateIdentifier)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        try Data(#"{"schemaVersion":8,"notes":[]}"#.utf8).write(to: url)
        XCTAssertThrowsError(try NotesArchive.read(from: url)) {
            XCTAssertEqual($0 as? NotesArchiveError, .unsupportedVersion(8))
        }
    }
}

final class LegacyPreferencesBackupTests: XCTestCase {
    func testMalformedIndexAndExactLegacyBytesRemainRecoverable() throws {
        let rich = Data([0, 0x7f, 0xff, 0x01])
        let domain: [String: Any] = [
            LegacyImporter.indexKey: 41,
            "Café 👨‍👩‍👧‍👦": "Exact Unicode: Cafe\u{301}\n東京",
            "ALURichText::Café 👨‍👩‍👧‍👦": rich,
            "Café 👨‍👩‍👧‍👦radiusInMetersK£y": 123.5,
            "settings": ["enabled": true, "last": Date(timeIntervalSince1970: 42)]
        ]
        let data = try LegacyPreferencesBackup.encode(domain: domain, bundleIdentifier: "com.nathanfennel.A2Z")
        XCTAssertTrue(data.starts(with: Data("bplist".utf8)))
        let restored = try LegacyPreferencesBackup.decode(data, expectedBundleIdentifier: "com.nathanfennel.A2Z")
        XCTAssertTrue(NSDictionary(dictionary: domain).isEqual(to: restored))
        XCTAssertEqual(restored[LegacyImporter.indexKey] as? Int, 41)
        XCTAssertEqual(restored["ALURichText::Café 👨‍👩‍👧‍👦"] as? Data, rich)
        XCTAssertEqual((restored["Café 👨‍👩‍👧‍👦"] as? String)?.utf8.map { $0 },
                       (domain["Café 👨‍👩‍👧‍👦"] as? String)?.utf8.map { $0 })
    }

    func testRejectsWrongApplicationVersionAndMalformedDomain() throws {
        let valid = try LegacyPreferencesBackup.encode(domain: [:], bundleIdentifier: "com.nathanfennel.A2Z")
        XCTAssertThrowsError(try LegacyPreferencesBackup.decode(valid, expectedBundleIdentifier: "another.app"))
        XCTAssertThrowsError(try LegacyPreferencesBackup.encode(domain: [:], bundleIdentifier: ""))
        let malformed = try PropertyListSerialization.data(fromPropertyList: [
            "schemaVersion": 1, "sourceBundleIdentifier": "com.nathanfennel.A2Z", "localPreferences": ["not a dictionary"]
        ], format: .binary, options: 0)
        XCTAssertThrowsError(try LegacyPreferencesBackup.decode(malformed, expectedBundleIdentifier: "com.nathanfennel.A2Z"))
        let wrongVersion = try PropertyListSerialization.data(fromPropertyList: [
            "schemaVersion": 2, "sourceBundleIdentifier": "com.nathanfennel.A2Z", "localPreferences": [:]
        ], format: .binary, options: 0)
        XCTAssertThrowsError(try LegacyPreferencesBackup.decode(wrongVersion, expectedBundleIdentifier: "com.nathanfennel.A2Z"))
    }
}

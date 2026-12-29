import SwiftUI
import UniformTypeIdentifiers

@objc(ALULibraryBuilder)
public final class ALULibraryBuilder: NSObject {
    @objc(makeControllerWithNotes:create:delete:editor:save:cards:storageWarning:)
    public static func makeController(notes: @escaping () -> [[String: Any]], create: @escaping (String) -> Bool, delete: @escaping (String) -> Void, editor: @escaping (String) -> UIViewController, save: @escaping (UIViewController) -> Void, cards: @escaping () -> UIViewController, storageWarning: String?) -> UIViewController {
        UIHostingController(rootView: NotesLibraryView(load: notes, create: create, delete: delete, editor: editor, save: save, cards: cards, storageWarning: storageWarning))
    }
}

private struct LibraryNote: Identifiable {
    let title: String
    let text: String
    let id: String
    let summary: String
    let styledTitle: AttributedString
    let color: Color
    let icon: UIImage?
    let styleColor: Color?
    let styleIntensity: Double
}
private struct NoteDestination: Identifiable {
    let id: String
    let controller: UIViewController
}

private struct NotesLibraryView: View {
    let load: () -> [[String: Any]]
    let create: (String) -> Bool
    let delete: (String) -> Void
    let editor: (String) -> UIViewController
    let save: (UIViewController) -> Void
    let cards: () -> UIViewController
    let storageWarning: String?
    @State private var notes: [LibraryNote] = []
    @State private var query = ""
    @State private var newTitle = ""
    @State private var adding = false
    @State private var deletion: LibraryNote?
    @State private var destination: NoteDestination?
    @State private var titleRejected = false
    @State private var confirmBackup = false
    @State private var preparingBackup = false
    @State private var backupDocument: LegacyPreferencesRecoveryDocument?
    @State private var exportingBackup = false
    @State private var backupFailed = false
#if DEBUG
    @State private var migrationPreviewPresented = false
#endif

    private var filtered: [LibraryNote] {
        notes.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.text.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        NavigationStack {
            List {
                if let storageWarning {
                    Section {
                        Label("Note recovery needed", systemImage: "externaldrive.badge.exclamationmark")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .accessibilityAddTraits(.isHeader)
                        Text(storageWarning).foregroundStyle(.secondary)
                        Button { confirmBackup = true } label: {
                            Label("Export recovery copy", systemImage: "square.and.arrow.up")
                        }
                        .disabled(preparingBackup)
                        if preparingBackup { ProgressView() }
                    }
                }
                if storageWarning == nil {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("A little order for your thoughts.").font(.title2.bold())
                            Text("\(notes.count) notes, always in alphabetical order.").foregroundStyle(.secondary)
                        }.padding(.vertical, 10)
                    }
                }
                Section("Your notes") {
                    if filtered.isEmpty {
                        if storageWarning == nil {
                            Text(query.isEmpty ? LocalizedStringKey("Create a note to get started.") : LocalizedStringKey("No notes match your search.")).foregroundStyle(.secondary)
                        } else {
                            Text("Your original library has not been changed.").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(filtered) { note in
                        Button { destination = NoteDestination(id: note.id, controller: editor(note.title)) } label: {
                            HStack(alignment: .top, spacing: 14) {
                                Group {
                                    if let icon = note.icon { Image(uiImage: icon).resizable().scaledToFit() }
                                    else { Text(String(note.title.prefix(1)).uppercased()).font(.title2.bold()).foregroundStyle(note.color) }
                                }.frame(width: 44, height: 50)
                                    .background(note.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(note.styledTitle).font(.headline)
                                    Group {
                                        if note.text.isEmpty { Text("Empty note") } else { Text(verbatim: note.text) }
                                    }.font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                                    if !note.summary.isEmpty { Text(note.summary).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer(minLength: 0)
                            }.padding(.vertical, 5)
                        }.buttonStyle(.plain)
                        .listRowBackground(note.styleColor.map { $0.opacity(note.styleIntensity * 0.25) } ?? Color(uiColor: .secondarySystemGroupedBackground))
                        .contextMenu {
                            ShareLink(item: note.title + "\n\n" + note.text)
                            Button("Delete", role: .destructive) { deletion = note }
                        }
                        .swipeActions { Button("Delete", role: .destructive) { deletion = note } }
                    }
                }
            }
            .navigationTitle("A to Z Notes")
            .searchable(text: $query, prompt: "Search titles and notes")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button { destination = NoteDestination(id: "card-library", controller: cards()) } label: { Label("Card library", systemImage: "rectangle.stack") }
                        Button { destination = NoteDestination(id: "nearby", controller: ALUNoteAttachmentsBuilder.makeNearbyController()) } label: { Label("Nearby reminders", systemImage: "location") }
                        Button { confirmBackup = true } label: { Label("Export local note data", systemImage: "square.and.arrow.up") }
                            .disabled(preparingBackup)
                    } label: { Label("Library options", systemImage: "line.3.horizontal.circle") }
                    .disabled(storageWarning != nil)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { newTitle = ""; adding = true } label: { Label("New note", systemImage: "square.and.pencil") }
                        .keyboardShortcut("n")
                        .disabled(storageWarning != nil)
                }
            }
#if DEBUG
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { migrationPreviewPresented = true } label: { Label("Preview legacy migration", systemImage: "doc.badge.clock") }
                    } label: {
                        Label("Development tools", systemImage: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $migrationPreviewPresented) { LegacyMigrationPreviewScreen() }
#endif
            .alert("New note", isPresented: $adding) {
                TextField("Title", text: $newTitle)
                Button("Create") {
                    let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return }
                    if create(title) {
                        reload()
                        if let note = notes.first(where: { $0.title == title }) {
                            destination = NoteDestination(id: note.id, controller: editor(note.title))
                        }
                    } else { titleRejected = true }
                }.disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
            .alert("This title is unavailable", isPresented: $titleRejected) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Choose a different title to protect existing notes and settings.")
            }
            .confirmationDialog("Export local note data?", isPresented: $confirmBackup, titleVisibility: .visible) {
                Button("Choose where to save") { prepareRecoveryCopy() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This copy includes the app's local notes, rich text and preferences, including saved reminder locations. Separate attachments and iCloud files are not included. You choose where the copy is saved.")
            }
            .fileExporter(isPresented: $exportingBackup, document: backupDocument, contentType: .propertyList,
                          defaultFilename: "AtoZ-local-note-recovery") { result in
                backupDocument = nil
                if case .failure(let error) = result, (error as NSError).code != NSUserCancelledError {
                    backupFailed = true
                }
            }
            .alert("Recovery copy could not be saved", isPresented: $backupFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("No original notes or settings were changed.")
            }
            .confirmationDialog("Delete this note?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible) {
                Button("Delete note", role: .destructive) { if let deletion { delete(deletion.title); reload() }; deletion = nil }
            }
            .sheet(item: $destination, onDismiss: reload) { target in
                VStack(spacing: 0) {
                    if target.id != "nearby" {
                        HStack { Spacer(); Button("Done") { save(target.controller); destination = nil }.font(.headline).padding() }
                    }
                    NoteEditorBridge(controller: target.controller, save: save).ignoresSafeArea(edges: .bottom)
                }
            }
            .onAppear(perform: reload)
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ALULibraryChanged"))) { _ in reload() }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ALUNoteIconDidLoadNotification"))) { _ in reload() }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ALUOpenNote"))) { notification in
                reload()
                let stableID = notification.userInfo?["id"] as? String
                let legacyTitle = notification.userInfo?["title"] as? String
                if let note = notes.first(where: { candidate in
                    if let stableID, !stableID.isEmpty { return candidate.id == stableID }
                    return candidate.title == legacyTitle
                }) {
                    if let destination { save(destination.controller) }
                    destination = NoteDestination(id: note.id, controller: editor(note.title))
                }
            }
        }.tint(.indigo)
    }
    private func prepareRecoveryCopy() {
        guard !preparingBackup else { return }
        preparingBackup = true
        // Explicit user action only. Read the app's persistent domain (not
        // dictionaryRepresentation, which includes other preference domains).
        Task { @MainActor in
            let data = await Task.detached(priority: .userInitiated) { () -> Data? in
                guard let bundleID = Bundle.main.bundleIdentifier,
                      let domain = UserDefaults.standard.persistentDomain(forName: bundleID) else { return nil }
                return try? LegacyPreferencesBackup.encode(domain: domain, bundleIdentifier: bundleID)
            }.value
            preparingBackup = false
            guard let data else { backupFailed = true; return }
            backupDocument = LegacyPreferencesRecoveryDocument(data: data)
            exportingBackup = true
        }
    }

    private func reload() {
        notes = load().compactMap { item in
            guard let title = item["title"] as? String else { return nil }
            return LibraryNote(title: title, text: item["text"] as? String ?? "", id: item["id"] as? String ?? title,
                summary: item["summary"] as? String ?? "",
                styledTitle: (item["styledTitle"] as? NSAttributedString).map { original in
                    var styled = AttributedString()
                    original.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: original.length)) { value, range, _ in
                        var run = AttributedString(original.attributedSubstring(from: range).string)
                        run.foregroundColor = Color(uiColor: value as? UIColor ?? .label)
                        styled += run
                    }
                    return styled
                } ?? AttributedString(title), color: Color(uiColor: item["color"] as? UIColor ?? .label),
                icon: item["icon"] as? UIImage, styleColor: (item["styleColor"] as? UIColor).map { Color(uiColor: $0) },
                styleIntensity: item["styleIntensity"] as? Double ?? 0)
        }
    }
}

private struct LegacyPreferencesRecoveryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.propertyList] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct NoteEditorBridge: UIViewControllerRepresentable {
    let controller: UIViewController
    let save: (UIViewController) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(save: save) }
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) { coordinator.save(controller) }
    final class Coordinator {
        let save: (UIViewController) -> Void
        init(save: @escaping (UIViewController) -> Void) { self.save = save }
    }
}


#if DEBUG
/// The developer preview is deliberately synthetic. It has no read access to
/// personal notes and no write access to the default store or iCloud.
private struct LegacyMigrationPreviewScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var result: MigrationPreview?
    @State private var verification: String?

    private static let sample = LegacySnapshot(
        preferences: [
            LegacyImporter.indexKey: ["Café plan ☕️", "Shopping", "Empty note"]
                .joined(separator: LegacyImporter.separator),
            "Café plan ☕️": "Écrire une note.\n日本語はそのまま。",
            "Shopping": "Apples\nMilk",
            "Empty note": "",
            "ShoppinglistModeEnabled": true
        ],
        documents: ["Shopping": Data("Apples\nOat milk".utf8)]
    )

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("This test uses sample notes. It does not read or modify your notes.")
                    Button("Preview sample notes") { result = LegacyImporter.preview(Self.sample); verification = nil }
                }
                if let result {
                    Section("Recovered sample notes") {
                        ForEach(result.notes, id: \.id) { note in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(note.title).font(.headline)
                                if let sampleText = note.blocks.first?.text, !sampleText.isEmpty {
                                    Text(sampleText).foregroundStyle(.secondary)
                                } else {
                                    Text("Empty note").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Section("Verification") {
                        Text("\(result.issues.count) item(s) to review. Where two copies differ, both are kept.")
                        Button("Test export and readback") { verify(result) }
                        if let verification { Text(verification) }
                    }
                }
            }
            .navigationTitle("Migration preview")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func verify(_ result: MigrationPreview) {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("a2z-demo-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        do {
            var archive = NotesArchive()
            let initial = archive.addNew(result)
            let repeated = archive.addNew(result)
            try archive.writeNew(to: path)
            guard try NotesArchive.read(from: path) == archive, repeated == 0 else {
                verification = "The exported sample did not match."
                return
            }
            verification = "\(initial) sample notes restored, including both copies of the conflicting note. No duplicates on retry."
        } catch {
            verification = "The sample could not be exported. No original notes were changed."
        }
    }
}
#endif

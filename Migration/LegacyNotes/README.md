# A to Z Notes revival: migration pilot

The current app already reads existing notes; keep that path intact. This is
a separate, versioned archive and diagnostic preview. It does not activate a
migration, enumerate iCloud, overwrite the legacy store, or configure sync.

## Test

- Run `swift test --package-path Migration/LegacyNotes`.
- Build the debug iPhone/iPad app, then open the ellipsis menu → Preview legacy
  migration → Preview sample notes → Test export and readback. The walkthrough
  uses only built-in sample notes, including one local/iCloud disagreement. It
  writes to a throwaway file, verifies the readback and deletes that test file.
- The release build does not expose the diagnostic screen.

## Release gates

1. Recover Apple's exact 2017 issue from the original listing before proposing
   a review reply. Keep the existing app identity.
2. Collect representative *copies* of legacy preferences, local card assets and
   iCloud UIDocuments through an explicitly chosen in-app export, without
   staging real notes in Git or fixtures. Decode both original RTF and RTFD,
   preserve exact Unicode, compare local and iCloud payloads, and keep damaged
   content in a recovery view. A title collision that the old store already
   collapsed cannot be repaired by the importer alone. Confirm where legacy
   pinned locations, colors, and other metadata actually live before claiming
   preservation. Do not equate copied rich-text bytes with interactive rendering.
3. Build the new app store around versioned note IDs and typed text/drawing/image
   attachments (not titles as keys), links and metadata. Start with an opt-in
   side-by-side import; retain undo/export and save atomically. Use a private
   cross-device sync design, verifying account boundaries, offline edits,
   duplicate prevention, rename, delete/tombstone handling and conflicts. The
   original iCloud documents remain untouched. Cover iPhone compact/wide and Duo
   postures, iPad multitasking, and native Mac in the release build.
4. Compose/edit multiline rich content and annotate photos without flattening
   the source. Accept content the system Share sheet actually supplies (text,
   links, files, photos and optional exported mail); do not promise direct
   mailbox access. Support alphabetical, date/metadata and manual order.
5. Adapt Pantry Pages' foreground camera + microphone session. Sample images
   at bounded intervals; use local speech recognition and OCR, then open a
   timestamped editable note draft. No silent background capture or upload
   fallback. Offer optional supported Apple Intelligence formatting first.
   Any later custom provider key goes in Keychain, with explicit opt-in and
   review of which note content would be sent. Core notes and import work
   without it.

## Local preference recovery copy (January candidate)

The release library offers an explicit, system file-exporter action for a
binary property-list recovery copy of the application's own persistent
preferences domain. It also offers this action if a malformed or overlapping
legacy index is held. The copy preserves the exact original raw index,
note/RTFD bytes and settings including saved reminder locations, but not
separate Application Support attachment files, icon files or iCloud documents.
The user chooses the saved location. No repair, import, cloud transfer, or
automatic collection occurs. This is a recovery copy, not a complete migration.

# January release candidate: local-data safety

Identity remains A to Z Notes, com.nathanfennel.A2Z, Apple ID 1016741170.
This candidate builds on the feature-complete iOS build 3014 source, not the
older recovered repository or the stale master checkout. It is not a new
uploaded build.

## Actual changes

- Integrates the synthetic legacy archive/migration pilot into the current
  library with its DEBUG-only preview. Release users can explicitly export a
  binary property-list recovery copy of their app-local persistent preferences
  via the system file exporter. It includes local note text, RTFD and settings
  (including saved reminder locations), not standalone attachments or iCloud.
- Loading the legacy index does not delete an empty trailing entry or rewrite
  duplicates. New note/rename requests validate the full legacy key space in
  both directions, including old unindexed values and Unicode collisions.
  Ambiguous data is held with a recovery/export path, not silently reinitialized.
- Closed/deleted editor callbacks cannot recreate the old raw preferences.
  Rich encoding errors retain the previous recoverable bytes. Explicitly
  deleting an unopened note clears its exact manual reminder and settings;
  delayed reverse geocoding cannot restore an obsolete location preference.
- A reminder's valid stable note ID takes precedence over its old title.
  Legacy notifications with no ID can still use their original title.
- The library's icon buttons use the declared iOS 16-compatible Label form;
  added user-facing backup, title errors and recovery copy use localization APIs.

## Checks completed

- Legacy migration/backup Swift package: 10/10 tests pass (synthetic only).
- Actual Foundation legacy-storage-policy host harness: 40/40 checks pass.
- Swift source parsed in DEBUG and Release; Xcode project plist lint and git
  diff whitespace checks pass. No full iOS compiler/build/physical test claimed.

## Next release work

Build and exercise an isolated iOS target with synthetic clean and corrupt
legacy fixtures, preserving original inputs. Verify normal creation/editing,
title collision refusal, rename and delete/recreate, styled/RTFD notes, explicit
recovery export/readback, interrupted geocoder and actual region identity,
iPhone/iPad appearance and accessibility. Run the existing line-formatting,
polish, metadata, icon/privacy and place discovery regressions. Use a new build
number confirmed unused in App Store Connect. Do not select or upload build
3014 as this newer source candidate.

A native macOS target and reviewed complete UUID/attachment migration and
cross-device synchronization remain separate work; do not claim them shipped.
The original App Store removal issue must be checked in the exact review
record, and current rights/privacy, screenshots, support and privacy URLs
must be verified before resubmission. Never reuse the old historical listing's
data-collection, sync, or device-platform claims.

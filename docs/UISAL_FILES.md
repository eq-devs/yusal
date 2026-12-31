# Üisal design files

Every .uisal file contains gzip-compressed UTF-8 design JSON. The inner
schemaVersion describes the design. Both the file and the decoded payload
are limited to 10 MiB. A design is written as the oldest version that holds
everything in it: apps not updated yet open what they know all of, and
refuse the rest instead of saving it without. Which version each field came
with is in lib/features/editor/engine/core/serialization/schema_versions.dart
(5 is what 0.4.0 reads); a new field is declared there under a new version. Decoding limits output and checks size and CRC32.
The file is compressed, not encrypted.

Native apps write uisal-projects/<id>/document.uisal using a temporary
file and an atomic rename. Web storage uses Base64 in uisal:<id>, with
separate index, preview and side-file keys. Saved versions use .uisal.
Designs of earlier versions (projects/<id>/document.house, house:<id> on
the web) are copied over at start with the same id, together with their
versions, trash mark and traced photos. The old copy is only read and
stays where it is. Each is copied once: the ids done are kept in
uisal-projects/brought.json (uisal-brought on the web), so a design
deleted later does not come back. Import also takes plain JSON up to
schemaVersion 5 (.house files exported before), told by content.
Backup and published snapshots still use JSON over the existing API.

## Verification

Run flutter pub get, flutter test and flutter analyze --fatal-infos.
Inspect the golden-diffs artifact before accepting new baselines.

- Save, reopen and share a new design across Android, iOS and Web.
  Compare dimensions, quantities and cost. Reject bad CRCs.
- Send a builder link twice, move a wall, save and send again. Only the
  last send should create a new link.
- Back up, edit, trash, restore from cloud and recover the newer local
  version from trash. Both designs must still be present.
- Switch accounts and check that private drafts stay hidden.
- Record payments and apply supplier prices using default KZT. Check the
  payment history and compare preview with the resulting subtotal.

# Üisal design files

Every .uisal file contains gzip-compressed UTF-8 design JSON. The inner
schemaVersion describes the design. Both the file and the decoded payload
are limited to 10 MiB. Decoding limits output and checks size and CRC32.
The file is compressed, not encrypted.

Native apps write uisal-projects/<id>/document.uisal using a temporary
file and an atomic rename. Web storage uses Base64 in uisal:<id>, with
separate index, preview and side-file keys. Saved versions use .uisal.
The app leaves pre-existing local .house files and their storage alone.
They are absent from the new project list. Import rejects plain JSON,
including a legacy file renamed to .uisal. No automatic migration runs.
Backup and published snapshots still use JSON over the existing API.

## Verification

Run flutter pub get, flutter test and flutter analyze --fatal-infos.
Inspect the golden-diffs artifact before accepting new baselines.

- Save, reopen and share a new design across Android, iOS and Web.
  Compare dimensions, quantities and cost. Reject old files and bad CRCs.
- Send a builder link twice, move a wall, save and send again. Only the
  last send should create a new link.
- Back up, edit, trash, restore from cloud and recover the newer local
  version from trash. Both designs must still be present.
- Switch accounts and check that private drafts stay hidden.
- Record payments and apply supplier prices using default KZT. Check the
  payment history and compare preview with the resulting subtotal.

# Privatium MVP plan

Dec 26, 2026

## Summary and settled decisions

Privatium is being rebuilt as a local-first Flutter app for Android and macOS. Every word stays encrypted on the device and in Google Drive. The new code lives in the repo PrivatiumReworked, and the app keeps the name Privatium. The old Next.js repo (cnhy-nero-diskard/privatium) stays untouched as a read-only reference.

This plan is the brief for the agent that builds the MVP. It is a set of milestones with acceptance checks, not an OpenSpec change. Structured OpenSpec work starts after the MVP ships.

| Area | Decision |
| --- | --- |
| Framework | Flutter, one codebase |
| MVP targets | Android (lead) and macOS, from day one |
| Later targets | Windows (no Windows PC right now), iOS (no iPhone) |
| Local store | Encrypted SQLite (SQLCipher) with full-text search, works offline |
| Cloud | Google Drive hidden app folder (appDataFolder, drive.appdata scope). Dropbox later behind a storage adapter |
| Sync | Per-device append-only encrypted change files, hybrid logical clock, newest wins per record, tombstones |
| Sync timing | On app open, on leaving the app, and a manual Sync button |
| Encryption | XChaCha20-Poly1305 files, padded to size buckets. Text, titles, dates, moods, tags and folders are all encrypted |
| Keys | Random 256-bit data key, wrapped by Argon2id(password) and by a one-time 24-word recovery code |
| Unlock | Password or biometrics, key held in Android Keystore / macOS Keychain, auto-lock |
| Content | Rich text (Quill Delta), text only, no attachments in v1 |
| MVP features | Entries, tags, folders, mood, search, Diaro import, old-Privatium import |
| Out of scope | AI of any kind, analytics, crash reporting, photos, sharing, web version |

The recovery code is assumed yes. It was suggested and not yet confirmed (see Open questions).

## Architecture overview

The app core does all encryption on the device. The UI only ever sees plain rows from the local database, and Drive only ever sees sealed files.

*Diagram: Text is sealed on the device; Drive only holds encrypted files (architecture · one device and its Drive folder)*

Each device (Android phone, Mac)\
Flutter UI · editor, lists, filters, search\
App core · vault: keys, lock, unlock · sync: HLC, merge, outbox\
Encrypted DB · SQLCipher · full-text search\
Key store · Android Keystore · macOS Keychain\
Google Drive, hidden app folder\
keyring.enc · data key, wrapped twice\
ops.\<device>.\<seq>.enc · append-only, one stream per device\
snap.\<device>.\<hlc>.enc · full copy for a new device\
Google sees file count, padded\
sizes and upload times only\
sealed files

The core has three parts: the vault (keys, unlock, auto-lock), the repository (the schema and queries), and the sync engine (outbox, HLC, merge, and the storage adapter). The storage adapter is the only code that knows about Google Drive, so Dropbox can be added later as a second adapter.

## Data model

The local database holds plain rows inside an encrypted SQLCipher file, so filters, sorting and search are ordinary SQL. Every record has a UUIDv7 id made on the device (an imported entry has another kind, see Imports), an HLC stamp for its last change, and a tombstone instead of a hard delete.

| Table | Columns | Notes |
| --- | --- | --- |
| entries | id, kind (entry or quick\_note), entry\_date (YYYY-MM-DD), entry\_time (HH:MM, optional), title, body\_delta (Quill Delta JSON), body\_text (plain text for search), mood (1 to 5, nullable), folder\_id (nullable), tag\_ids (JSON list), created\_at, updated\_hlc, deleted\_hlc, source, source\_ref, extras (JSON), made\_from (JSON list) | One row is one sync record, tag set included |
| folders | id, name, color, sort\_order, created\_at, updated\_hlc, deleted\_hlc, merged\_into | Entries point at folders by id, never by name |
| tags | id, name, name\_key (lowercase, trimmed), created\_at, updated\_hlc, deleted\_hlc, merged\_into | Unique on name\_key among live tags |
| entry\_tags | entry\_id, tag\_id | Rebuilt from entries.tag\_ids on every write, used for counts and filters |
| entries\_fts | FTS5 over title, body\_text | Kept in step by triggers |
| sync\_cursor | device\_id, last\_seq\_applied | One row per remote device seen |
| outbox | seq, record\_type, record\_id, payload, written\_at | Local changes not yet uploaded |
| uploads | seq, file | Sealed files that have their number, but may not be in Drive yet |
| meta | key, value | schema\_version, this device’s id, data key id |

- **Entry date vs created\_at:** entry\_date is the day the entry is about and can be edited. created\_at is when the row was made and never changes.
- **Quick notes:** kind says so. An empty body no longer means quick note, which was how the old app decided.
- **Mood:** an integer from 1 (very sad) to 5 (very happy). Labels and icons live in code, so they can change without touching data.
- **Tags on the entry:** the entry carries its own tag id list. Adding or removing a tag changes the entry’s updated\_hlc, so tag edits sync and resolve like any other edit.
- **Merging duplicate tags and folders:** when two devices create the same tag or folder offline, the one with the lower id wins. The other is tombstoned with a merged\_into pointer, and entries are repointed on read. The tombstone’s stamp is one tick after the newer of the two, so a name that someone has changed since wins over it.
- **made\_from:** the stamps of the versions of the entry that this one was made from, as the other devices know them. The newest comes first, and there are 20 at most. See Merge rule.
- **source and source\_ref:** record where an entry came from (app, diaro, privatium) and its id there, so an import can be run twice without duplicates.
- **extras:** holds fields the MVP does not show, such as Diaro location or weather, so nothing from an import is thrown away.
- **Migrations:** numbered, versioned schema migrations run at open (drift’s migration system). There are no ad-hoc scripts and no plaintext fallback: a value that fails to decrypt or parse is an error, never shown as data.

## File and sync format

Each device writes only its own numbered change files to Drive and reads everyone else’s. No file is ever rewritten by two devices, so two devices editing offline never overwrite each other’s files.

### Drive layout

Everything lives in the hidden appDataFolder. Names are flat, and the app lists files by name prefix.

| File name | Written by | Holds |
| --- | --- | --- |
| keyring.enc | First device, updated on password change | The wrapped data key (see Key handling) |
| device.\<deviceId>.enc | Each device. Again after an update of the app, or when it has a new name | Device name and platform, and the version and build number of the app, encrypted. Up to 1.0.1, the last two are missing |
| ops.\<deviceId>.\<seq>.enc | Each device, append only | A batch of changed records. seq is 12 digits, zero padded, starts at 1, never reused |
| snap.\<deviceId>.\<hlc>.enc | Any device, now and then | Every live record and tombstone, plus the per-device seq it covers |
| update.enc | The Mac, whenever it sends a new version of the app. There is one, and it is replaced | The update note: which version that is, what’s new in it, which Android it needs, and the size and hash of its file |
| update.\<build>.apk | The Mac, before the note | That version of the app, as Android installs it. build is the build number, 12 digits, zero padded. This is the only file that isn’t encrypted |

deviceId is a random UUID made at first launch. It says nothing about the device.

The two update files came with version 1.1.0 (decided on Dec 29, 2026, issue 6). An app that doesn’t know them, or any other name, leaves them alone.

### Encrypted file layout

| Bytes | Field | Value |
| --- | --- | --- |
| 0 to 3 | magic | ASCII PRVT |
| 4 | version | The version of the format, which each type has for itself. All are 1 so far |
| 5 | type | 1 ops batch, 2 snapshot, 3 device record, 4 draft (never uploaded, see On each device), 5 update note |
| 6 to 21 | key\_id | 16 bytes naming the data key used |
| 22 to 45 | nonce | 24 random bytes |
| 46 to end | ciphertext + 16-byte tag | XChaCha20-Poly1305 |

- **Associated data:** the 46 header bytes plus the file name. A file renamed or swapped with another fails to decrypt.
- **Plaintext:** a 4-byte length (the first byte is the highest), then UTF-8 JSON, then zero bytes up to the bucket size.
- **Size buckets:** 4 KiB, 16 KiB, 64 KiB, 256 KiB, then whole multiples of 256 KiB. A short note and a long entry look the same from outside.
- **No compression:** compressed sizes leak content, and padding already hides length.
- **Ops batch JSON:** device\_id, seq, and a list of records. Each record is type (entry, folder or tag), id, hlc, deleted, and the full record. Records are whole states, never diffs. All folders and tags that have changed go into the same file, as two of them may have traded names.
- **Changes to the format:** a file whose version is higher than the app knows is refused, and the app asks for an update. So a field may only be added together with a new version, or an older app would drop it when it saves the record. That goes for records that every device can save. A device record and an update note are only ever written by whoever made them, so they can get more fields without a new version, and an older app leaves out the ones it doesn’t know. These have to stay optional, as an older app doesn’t write them (decided on Dec 29, 2026, issue 6).
- **Update note JSON:** version (such as 1.2.0), build (the build number), size (of the APK, in bytes), sha256 (of the APK, in hex), and news (what’s new, as plain text). These five never change or go, and the version of this type stays 1 for good. From 1.1.1 on, there is also android (the oldest API level that the APK runs on), which is optional like all that may still come. The note is how an app that can’t read the other files any more finds out that there is a newer one. test/updates/sealed\_update.json is a sample that every version has to be able to read.
- **Batch size:** one file per push. A push over 256 KiB is split into several files with consecutive seq numbers.

### Hybrid logical clock (HLC)

An HLC stamp is wall-clock milliseconds, a 16-bit counter, and an id, compared in that order. The id is the device’s, or else a writer id (see below). It is stored as one sortable string, for example 001766710800000-0003-\<deviceId>.

- **On a local change:** the stamp is the larger of now and the last stamp plus one tick.
- **Writer id:** a stamp that is one tick after the last one doesn’t have the device id, but a random one that is made each time the journal is opened. Two copies of a device go by the same device id until they sync. With a clock that is behind the last stamp, both went on from there in the same way, and gave two different changes the same stamp (fixed after 1.0.0, issue 10). Stamps straight from the clock keep the device id, which the clock guard needs.
- **On reading a remote stamp:** the local clock moves up to at least that stamp, so later local edits always sort after what this device has seen.
- **Clock guard:** if a remote stamp is more than 5 minutes ahead of this device’s clock, the app warns that a device clock is wrong. It still applies the record.

### Merge rule

For each record id, the version with the highest HLC wins. A delete is just a version with deleted set, kept as a tombstone. Applying the same file twice changes nothing.

Every version of an entry lists the versions it was made from. If one is on the list of the other, nothing is in conflict, and the newer one takes the other’s place. Otherwise neither device knew what the other had written. The highest HLC still wins, and the version that loses is saved as an entry of its own, with “(conflict copy)” after its title. Two devices editing the same entry offline then keep both texts, whichever of them syncs first.

- **The same copy everywhere:** the copy’s id and stamp are made out of the version that lost. Every device that finds the conflict makes the same copy, so there is never more than one.
- **Outdated copies:** a device may go on writing from a version that another one has already copied. The copy gets a tombstone then, unless someone has changed it.
- **No copy of the same words:** there is none if both have the same title and text, as they do after the same import on two devices. If only the date, mood, folder or tags are different, the newest counts.
- **A page that is open:** if an entry changes while someone is writing in it, what they write wins, and the other version is kept as a copy.
- **Two versions with one stamp:** version 1.0.0 could make those, see Writer id. If they say the same, there is nothing to do. If not, neither can keep the stamp, as whatever was made from one of them can’t say which. They become a new version that was made from both, and a conflict copy of the one that lost. Which one wins, the new stamp and the copy’s id only depend on what the two say, so every device makes the same.
- **When in doubt, a copy:** a version lists the last 20 that it was made from. A device that has missed even more, and gets only the last one out of a snapshot, keeps its own as a copy. An old text can then come back, but none is ever lost.

This replaces the first version of the rule (decided on Dec 28, 2026). That one kept a copy only of what had never been uploaded, but uploaded everything before it looked. In a model of two devices, one of the texts was lost whichever synced first.

### Sync steps

1. **Pull:** list ops files for every device. For each device, download files with seq above its cursor, in order. Decrypt, check, merge, and move the cursor forward in one database transaction. Files of different devices are read in the order they were uploaded, so what a version was made from comes before it.
2. **Push:** if the outbox has rows, seal the next ops file and give it its number, which takes those rows out of the outbox in the same transaction. Then upload it. A failed upload leaves the sealed file for next time, and the same bytes are sent again.
3. **Gaps:** a missing seq stops that device’s pull at the gap and retries next sync. Nothing is skipped.
4. **Snapshots:** a device writes a snapshot when there are 500 ops files since the last one, or when a change comes 30 days after it. Both go by the times that Drive gives the files, as a device’s clock may be wrong. A new device starts from the newest snapshot, then looks at the older ones, and pulls the ops after them. Every device reads each snapshot once (about 4 MB for 1,000 entries), because nothing else may show that it has changes the device lacks. That goes for the older ones too: whoever wrote the newest may not have been shown one that another device had just uploaded. What each one covers is remembered, so after that the list of files is enough. If the newest one can’t be read, the device says that something may be missing. It goes on saying so until the device that wrote the damaged one has sent another, or until someone chooses Send everything again on this one. What is in the outbox is sealed first, so a snapshot only has versions that are in a file too. Deleting old ops files is left for after the MVP.
5. **Repair:** Google deletes the whole app folder when someone removes Privatium from their Drive. A device that misses files it has already read or written uploads what is missing again: keyring.enc, its device record and a snapshot. That goes before its own changes, and is read before anyone’s. A device that is stopped at a gap goes on from a snapshot that covers it. A keyring.enc that is damaged or missing is only replaced if the folder has this journal in it, or nothing else at all. One file that opens with this journal’s key shows that. If none does, the device writes nothing and says so.
6. **Two copies of a device:** a journal can be put back from a backup of the Mac, or be copied to a new one. If the next number of such a copy is taken already, or the folder doesn’t know its id, it goes on under a new id, and files that hadn’t arrived are sealed again under that. A text that someone replaced after the backup was made can come back as a conflict copy. If two copies upload for the first time within the same few seconds, they don’t notice each other. What one of them sent then stays on that device until it is changed again.
7. **Timing:** sync runs on app open, when the app goes to the background, and from a Sync button. It never blocks typing. When the journal locks, at most 8 MiB of sealed files are kept in memory to be sent without the key. That is checked before a file is read, and the rest goes with the next sync.
8. **Updates of the app:** as soon as a device has listed the folder, and before all the rest, it looks whether update.enc has changed, and only then reads it (decided on Dec 29, 2026, issue 6). So it finds out that there is a newer version also when only that one can read the keyring or the other files. If the note is damaged or can’t be fetched, the sync goes on without it. While someone is leaving the app, it isn’t looked at. It says nothing about whose folder this is, either: if it has another key, the other files tell. In the folder of another journal, there is no update for this one, and none can be sent there.

## Key handling and unlock

One random 256-bit data key encrypts everything. The password and the recovery code only lock and unlock that key, so changing the password never re-encrypts the journal.

### keyring.enc

This is a small JSON file in Drive. It holds only wrapped (encrypted) copies of the data key, never the key itself.

- **key\_id:** 16 random bytes, also written into every encrypted file’s header.
- **Password wrap:** the data key encrypted with XChaCha20-Poly1305 under a key from Argon2id(password, salt). The Argon2id settings sit beside it: memory, iterations, parallelism and a 16-byte salt. Start at 64 MiB, 3 iterations and parallelism 1, then tune at M1 so unlocking takes about 0.5 to 1 second on a mid-range Android phone.
- **Recovery wrap:** the same data key encrypted under a key from HKDF-SHA256 over the recovery code’s 256 bits.
- **Associated data:** each wrap is bound to “privatium-keyring-v1”, the key\_id and which wrap it is.
- **revision and check:** each wrap counts how often it was changed, so that devices can tell which password is the newest. check is an HMAC-SHA512 over the rest of the file, cut to 32 bytes, with a key from HKDF-SHA256(data key, “privatium-keyring-check-v1”). A device only takes over a keyring.enc from Drive if it is right, as nobody without the data key can make one. Otherwise a damaged or swapped file could lock every device out.

### Recovery code

The recovery code is 24 words from the standard BIP39 English list: 256 random bits plus a checksum. It is free and made on the device. The app shows it once at setup, and the user types back 3 of the words to prove they saved it. It unlocks the journal when the password is forgotten. Losing both the password and the code means the journal cannot be read by anyone, and setup says so plainly.

### On each device

- **Local database key:** HKDF-SHA256(data key, “privatium-sqlcipher-v1”), given to SQLCipher as a raw key, so SQLCipher’s own slow key step is skipped.
- **Stored key:** after the first unlock, the data key goes into the platform’s secure store: Android Keystore through flutter\_secure\_storage, and the macOS Keychain.
- **Biometric unlock:** the stored key needs a fingerprint, face or Touch ID to read. On Android use a Keystore key that requires user authentication (for example the biometric\_storage package). On macOS use a Keychain item with Touch ID access control. Password unlock always works as the fallback.
- **Auto-lock:** after 5 minutes in the background (adjustable: 1, 5 or 15 minutes), the app closes the database and drops the key from memory. A new choice counts once it is written.
- **Unsaved changes:** the lock never waits for them. Before the key is dropped, what an open page hasn’t saved is sealed with it, as draft.\<id>.enc next to the database. It is deleted if the last try to save works. Otherwise the app saves it after the next unlock, like any other change that was made from the version on the page, and says so. If that fails too, it stays, with a button to try again. On a full disk it is only in memory, and the app says that as well. The lock screen shows nothing of this.
- **A missing database:** if keyring.enc is there and journal.db is gone or empty, the app says so and creates nothing. The file can be put back, or someone starts with an empty journal under the same key, which gets everything back that was synced. During setup, an empty file named starting is there until the database is, so an interrupted setup isn’t taken for a loss.
- **A copy before an upgrade:** before a new version of the app changes the tables, it copies the database to journal.v\<tables>.\<day>.db, next to it, with the version of the tables and the day (decided on Dec 29, 2026, issue 6). If that day is still to come at an unlock, because of a wrong clock, the name gets the day of today as well, and that one counts until then. While it isn’t complete, it is named copying, and never counts. It is the same encrypted file, so the same key opens it, and it is never uploaded. Without a copy, nothing is changed: the journal stays locked, and the app says why. There is one at most. It goes at the first unlock after 30 days, as deleted entries live on in it until then, and when the journal joins another one, whose key doesn’t open it. On a Mac, someone can put it in the place of journal.db, as the README says, and a sync brings back the rest. On a phone, that takes a newer version of the app.

### Flows

1. **First setup:** make the data key, key\_id and recovery code. Ask for a password, write keyring.enc, show the recovery code, then upload keyring.enc.
2. **New device:** sign in to Google, download keyring.enc, enter the password or recovery code, unwrap the data key, then pull a snapshot and ops.
3. **A device with a journal of its own:** when Drive already has another journal, the two become one (decided on Dec 28, 2026). It takes the password or recovery code of the one in Drive, and the password of the one on the device, as for changing that. The database is copied, the copy is encrypted under that journal’s key and checked, and only then do it and the new keyring.enc take the place of the old ones, in one step. Then it syncs like any other device. Its old password and recovery code no longer work, and biometric unlock has to be turned on again.
4. **Change password:** unwrap with the old password, wrap again with a new salt, upload keyring.enc. Data files are untouched.
5. **New recovery code:** same as changing the password, for the recovery wrap.
6. **Data key rotation:** a new key\_id and a full re-encrypted snapshot. This is after the MVP. It has to keep update.enc under the old key until every device has a version that knows about the rotation. Under the new key, a phone with an older one couldn’t read which update it needs.

## Privacy rules

Nothing about the journal leaves the device unencrypted, and the app talks to Google Drive and nothing else. The only two exceptions are under Network.

- **No AI:** no model calls, no summaries, no API keys for AI services.
- **No telemetry:** no analytics, crash reporting, ads SDKs or remote config. Errors are logged on the device only, with no entry text in them.
- **Network:** the only hosts are Google’s sign-in and Drive endpoints. Code review checks for any other host. There are two exceptions. The first was decided on Dec 27, 2026: the import of old Privatium data reads from the one Supabase address that the user types in. It does so only while that import runs, only over HTTPS, and never writes there. The address and the keys are not saved. The second was decided on Jan 2, 2027: on a phone, a release build looks for a newer version of itself in the releases of this project on GitHub, and downloads that after a tap. For that it connects to github.com, and to the host under githubusercontent.com that GitHub sends downloads to, over HTTPS only, and follows GitHub to no other host. It does so after an unlock, at most once a day, or when someone taps “Check now”. A switch on the page of the update turns all of that off. A Mac never connects to GitHub. lib/updates/github\_releases.dart is the only way there.
- **Android screen:** FLAG\_SECURE on every screen, which blocks screenshots and blanks the preview in the recent-apps list.
- **Android keyboard:** text fields ask for no personalized learning (imePersonalizedLearning off in Flutter) and turn off suggestions in the password field.
- **macOS:** the window is hidden from screen sharing where the OS allows it, and the content is covered when the app is locked.
- **Backups:** Android auto-backup is off (allowBackup false), so the local database never lands in Google’s device backup. Drive holds only the encrypted files above, and the app itself once an update was sent.
- **Android installs:** REQUEST\_INSTALL\_PACKAGES, only for a newer version of this app that is signed with the same key (decided on Dec 29, 2026, issue 6). Android asks before each install, and no other app can reach the receiver that gets the result.
- **Drive scope:** only drive.appdata. The app cannot see the user’s other Drive files, and the files are hidden from the Drive app.
- **Metadata:** dates, moods, tags and folder names are inside the encrypted files. Google can see only the number of files, their padded sizes, upload times and the random device ids. An update adds the app itself, which isn’t encrypted: its version, its build number, and when it was sent. Nothing of the journal or its owner is in there, and the note about the update is encrypted like the rest (decided on Dec 29, 2026, issue 6). GitHub can see the IP address of a phone that looks there, when it does, and that Privatium asks. As that is after an unlock, it tells on which days the journal was opened. It can also see that a new version is downloaded, and how much of it was there already. It doesn’t see which version is installed, an id of the device, a cookie or a sign-in, or anything of the journal (decided on Jan 2, 2027).
- **Logs and clipboard:** no entry text in logs. Copying text out of an entry is allowed, since the user chose it.

## Imports

Both imports write straight into the new schema, and both can be run again safely: source and source\_ref stop the same entry from landing twice.

Reading comes first, and changes nothing. The app then shows what it found, and adds it only when the user says so, because an import can’t be taken back. If the journal changes while that is on the screen, such as by a sync, nothing is added. The app shows what it would do now, and asks again.

Entries from different sources are compared by their day, time and words. Spaces and line breaks between two words count as one space, but never as none: “now here” isn’t “nowhere”. What the app can’t decide is listed with a reason, and only added if the user ticks it. That is an entry which was skipped once because another one said the same, when none does now, and rows of a CSV file with the same words of which some are in the journal.

An imported entry’s id is made out of its source and source\_ref, so it is the same on every device. Importing the same journal on two devices then gives one entry for each, and not two, once they sync.

### Diaro CSV

Port the parser from the old repo (src/utils/importUtils.ts, parseCSV). Its columns are Date, Title, Text (or Content), Folder, Tag, Mood, Location and Weather, with dates like “8 JUNE 2025, 09:00 PM”.

Fix these bugs from the old parser while porting:

- **Day shift:** it turned dates into UTC strings, which moves a date one day earlier in the Philippines (UTC+8). Parse the day and time as local values and never convert them.
- **Time dropped:** it threw away the time. Keep it in entry\_time.
- **Mood squashed:** unknown moods became neutral, and anxious and calm mapped to moods the app did not have. Map known words to 1 to 5, and keep the original mood word in extras.
- **Missing date:** it used today’s date. Report the row as an error instead.
- **Dropped fields:** Location and Weather were ignored. Keep them in extras.

A row has no id. Its source\_ref is a hash of its day, time, title and text, so it is still known after it was put in another folder. If a file has rows that only differ in the rest (folder, tags, mood, location, weather or other columns), each of them has a hash of all of it instead, in whatever order they are. Rows that are the same in everything are one entry. Version 1.0.0 only took the first of such rows. The one that is in the journal from then is found by its folder, tags and other details, and the others are new. If someone has changed those since, the app asks, with the numbers of the rows.

Folders and tags are matched by lowercase name and created when missing. The import ends with a summary: added, skipped as duplicates, and rows with errors, each with its row number.

### Diaro backup

The user’s own Diaro file is a backup, so the app reads those too (decided on Dec 27, 2026). It is a ZIP file with DiaroBackup.xml in it, next to the photos. Every entry has an id of its own there, which goes into source\_ref. A CSV file has none, so its rows are known by what they say. An entry that Diaro has marked as archived may have been deleted there, so it is left out and listed.

### Old Privatium data

Read the old Supabase project directly, because the old app’s export drops every tag and saves entries it cannot decrypt as “\[Encryption Error\]”. The user supplies the Supabase URL, the key and the old encryption key once, on the device. They are used for this import and then discarded.

1. Read folders, tags, journals and journal\_tags.
2. Decrypt each field with the old scheme: AES-GCM, with the key from PBKDF2-SHA256, 100,000 rounds, using each field’s own salt. Some old rows hold plain text, which is accepted only in this importer.
3. Map mood words to 1 to 5. An entry with an empty body becomes kind quick\_note.
4. Link each entry to its folder by matching the decrypted folder name, since the old folder\_id column was never filled.
5. Keep the old integer id in source\_ref.
6. Any row that fails to decrypt is listed in the summary with its id and is never written as placeholder text.

The importer must not write to the old Supabase project.

## Milestones

Build in this order. Each milestone runs on both Android and macOS before the next one starts. The file format and key handling (M1 and the format in M5) are the parts that are costly to change later, so get them right even at speed.

### M0. Repo and skeleton

- [x] Flutter app named Privatium in PrivatiumReworked, with Android and macOS targets building
- [x] Package choices fixed and written in the README: drift with SQLCipher, flutter\_quill, flutter\_secure\_storage, local\_auth or biometric\_storage, googleapis, and a native Argon2id and XChaCha20-Poly1305 library (libsodium bindings or the cryptography package with its native add-on)
  - Picked: SQLCipher 4 through the build setting of the `sqlite3` package (`sqlcipher_flutter_libs` has reached end of life), `local_auth` with the biometric option in `flutter_secure_storage` instead of `biometric_storage`, and libsodium through `sodium`. On macOS that biometric option fails without an Apple signing identity (error -34018), but a Secure Enclave key guarded by Touch ID works in an unsigned build, so M1 should use that there.
- [x] CI runs flutter analyze and flutter test on every push
- [x] No packages that phone home: no Firebase, analytics or crash reporters

### M1. Vault

- [x] First-run setup makes the data key, password wrap and recovery code, and writes keyring.enc locally
  - Built: keyring.enc and the database are written after the three words are typed back, not before the code is shown as in Flows. Quitting setup halfway then leaves nothing behind. Passwords need at least 10 characters.
- [x] Argon2id settings tuned on a real Android phone and stored in keyring.enc
  - Built: 128 MiB, 4 iterations and parallelism 1. On a Xiaomi 14T a whole unlock then takes about 0.8 seconds. The starting point of 64 MiB and 3 iterations took only 0.3 seconds there, and 5 iterations sometimes more than 1. To measure another phone, run `flutter run --profile -t tool/argon2_timing.dart`.
- [x] SQLCipher database opens only with the derived key. The file on disk is unreadable without it
- [x] Unlock works by password, by recovery code and by biometrics on both platforms
  - Built: biometric unlock is offered after setup and off until then, so the data key is stored on the device only for people who want that. Turning it on asks for the password. The key is not kept by flutter\_secure\_storage or in the Keychain, but in a file sealed by an Android Keystore key or, on macOS, a Secure Enclave key. Opening it needs a new fingerprint, face or Touch ID every time, and it stops working when a fingerprint or face is added. This needs Android 9 and macOS 14, and on Android a fingerprint or face that the system rates as strong. Tried on a Xiaomi 14T, where face unlock isn’t, so only the fingerprint works. Touch ID works on a Mac. Adding a fingerprint has only been tried on the phone so far.
- [x] Auto-lock closes the database after the set time in the background
  - Built: in the background means whenever another app is in use, so on macOS also while the window is still visible. Android freezes an app soon after it leaves the screen, so there a small foreground service keeps it awake until it has locked. That matters: a Xiaomi 14T on battery froze the app after 7 seconds without it, and held back its alarm until the phone was charging again. With the service, it locked 5 minutes and 18 seconds after the screen went off. The alarm is still there for when the whole phone sleeps, and may be late, up to about 9 minutes for the 5-minute setting. Coming back after the set time always finds it locked. Setup counts too: left alone that long, it starts over with a new recovery code.
- [x] FLAG\_SECURE, allowBackup false and the no-learning keyboard flag are on
  - Built: all three are on. On a Xiaomi 14T, screenshots come out black and the app is blank in the recent apps list. Autofill is off too, so no password manager is offered the password, and so is copying the app’s data to a new phone.
- [x] Unit tests cover wrap and unwrap, a wrong password, a wrong recovery code and a damaged keyring
  - Built: the tests also open a keyring made by other tools (argon2-cffi, PyCryptodome and Python’s hmac), and check each algorithm against its published vectors, so the format is held to this plan and not to the app’s own code.

### M2. Local journal

- [x] Versioned schema and migrations as in Data model, with a test that migrates an older version’s database
  - Built: the test upgrades an encrypted journal with exactly the tables that M1 wrote. It ends up with the same tables, indexes and triggers as a new journal, which the test compares. An upgrade happens as a whole or not at all, and a journal from a newer version of the app is refused and left alone. As since M1, schema\_version is the number that drift keeps in the file. Beyond the table in Data model, `entries` has a whole-number key of its own, because the search index needs one that never changes, and `tags` has the merged\_into pointer. When the last page of a long entry is damaged, SQLCipher reads it as zeros without an error, so the app checks a column behind the text to notice that.
- [x] Create, edit and delete entries with the rich text editor. Delete writes a tombstone
  - Built: there is no save button. What is written is saved within 2 seconds, and at once when the page is left, the journal locks, the app quits or another app comes to the front. If it can’t be saved, leaving and quitting ask first. A new entry is only in the journal while it says something. Deleting asks first, and the tombstone keeps none of the entry’s words, only where it was imported from. Text from another app is pasted without its formatting or pictures. Text copied in the journal keeps its formatting. A link can be copied but not opened, because the app talks to no other host. flutter\_quill can’t ask the keyboard not to learn, so the app adds that to every request itself.
- [x] Entry date and time can be changed. created\_at never changes
  - Built: a new entry starts with the current day and time, and the time can be taken off.
- [x] Folders (name, color) and tags (create, autocomplete, assign, remove), with counts
  - Built: two folders can’t have the same name either, whatever the capitals. Deleting a folder or a tag doesn’t change the entries that had it. They only read as not having it, because a change to each of them would win over what another device has written there in the meantime.
- [x] Mood picker with five moods; quick notes as their own kind
  - Built: a quick note is one line, kept as its title. It can be turned into an entry.
- [x] Every change sets updated\_hlc and adds an outbox row
  - Built: a change takes the place of an older one of the same record that is still waiting in the outbox. Each row holds the whole record, so only the last one matters. Saving something that hasn’t changed does nothing.

### M3. Browse and search

- [x] Entries listed by month with incremental loading
  - Built: the newest first. The name of the month stays in view while its entries scroll past, with how many there are in all. The list starts with 100 entries, and reads twice as many each time someone nears its end.
- [x] Filters by folder, tag, mood, date range and quick-note mode, combinable
  - Built: one folder, any of the chosen moods, all of the chosen tags, a first and a last day, and only entries or only quick notes. What is set is shown next to the number of entries found, and can be taken off there one by one.
- [x] Full-text search over title and body, combinable with filters, under 100 ms on 5,000 entries
  - Built: an entry is found if it has every word of the search, or longer words that start with them. Accents and capitals make no difference. The list shows the part of the text where the words are, and marks them. On the Mac, a search in an encrypted journal of 5,000 entries takes about 5 ms, and at most 10.
- [ ] Touch layout on Android and pointer layout on macOS, both usable one-handed or by keyboard
  - Built: on Android, everything to press on the list is at the bottom, where a thumb gets to, and the filters slide up from there. On macOS the filters are next to the list, or behind a button when the window is narrow. The keys are Cmd+F to search, Cmd+N for an entry, Shift+Cmd+N for a quick note, Cmd+L to lock, Cmd+comma for the settings, the arrows and Enter in the list, and Escape or Cmd+\[ to go back. Cmd+L and Cmd+Q hide the journal at once, save what is open, and ask first if that fails. Both layouts were tried, in an emulator and in the Mac app. What is left is to try it in one hand, on the phone.

### M4. Imports

- [x] Diaro import, from a CSV file and from Diaro’s own backup, with the fixes in Imports, tested on the old repo’s sample file plus a real Diaro export
  - Built: the file is read where it is, a part at a time, so the app never makes an unencrypted copy of a journal. Location, weather and the original mood word are kept in extras. Photos and other files stay in the backup, and the app says how many there are. A backup that Diaro has encrypted can’t be read, so the app says which kind to make instead. Tried with the old sample file, with backups that others have published, and with a made-up one of 1,200 entries on both platforms. The user has imported their own backup on the phone.
- [x] Old-Privatium import from Supabase, tags included, with a summary of every row it could not read
  - Built: an entry is only added if all of its texts open with the encryption key. One whose words the old app had lost already is listed too. Every text has a key of its own, which takes a while to make: 500 entries took about 13 seconds on the Mac, and up to a minute in an Android emulator. What the old app had from Diaro is skipped if it is in the journal already, so Diaro comes first. The old app saved the day in UTC, so what was written in it before 8 in the morning in the Philippines is on the day before, and stays there. What it had from Diaro is on the day before at any time of the day, so the same entry is looked for on both days. Tried with made-up journals that the old app’s own code had encrypted, also out of the old repo’s tables behind PostgREST, the server that Supabase uses. It hasn’t been tried on the user’s own project, whose credentials they still have to find. That can be done at any later time.
- [x] Running either import twice adds nothing new
  - Built: that is also so for an entry that was changed or deleted in between. An entry that is in a CSV file and in a backup is known by its words, day and time. One that is skipped because another entry says the same leaves a tombstone, so it stays skipped when that entry changes. Such a tombstone has the lowest stamp there is. In M5 it must never win over an entry that another device did import.

### M5. Drive sync

- [x] Google sign-in with only the drive.appdata scope on both platforms; the token is kept in the secure store
  - Built: on Android, Google Play services ask which account to use and remember the permission. The app gets a token for an hour at a time, and keeps nothing. On macOS the browser asks, and comes back to an address on the Mac itself. The token that it brings back is kept in the encrypted journal, not in the Keychain. Without an Apple signing identity the newer Keychain fails (error -34018), and the older one only lets in the very build that wrote it. So nothing needs flutter\_secure\_storage any more, and it is gone from the app. The app connects to oauth2.googleapis.com and www.googleapis.com, and its client refuses any other host. Google’s library for Android also tells Google Play services on the phone how long its calls take. Turning sync off only makes the device forget the account. It doesn’t take the permission back at Google, as that could delete the app folder. On Dec 29, 2026, the user signed in on the phone and on the Mac, with a client of its own for each. Both use the same folder, and the Mac joined the phone’s journal.
- [x] A storage adapter interface (list, read, write, delete by name) with a Drive version and an in-memory version for tests
  - Built: the list also says how long each file is, its MD5 hash, and when Drive got it. Drive allows two files by the same name, such as when the answer to an upload got lost. Every device then takes the older one. Both versions have to pass the same tests, the Drive one with a stand-in that answers as Google’s documentation says.
- [x] File format, HLC, merge rule, conflict copies, snapshots and sync timing exactly as in File and sync format
  - Built: what turned out to be needed on the way was added to that section, with the merge rule as the biggest change. The app syncs when the journal is unlocked and whenever someone comes back to it. When they leave, it sends what is waiting, and what is saved after that, until the journal locks. Lock and Quit seal what is waiting first, and then send it without the key. Quitting waits 5 seconds for that at most. A new password goes out at once. On Android the Sync button is at the top, as the bar at the bottom has no room for it, and pulling the list down does the same. Besides the tests of each rule, there are made-up histories of two or three devices that write, delete, rename and lose their connection at random. All of them have to end up the same, without a text lost or there twice. The tests go through 60 of them, and thousands more have been tried. Whole copies of the app live through random days as well, in which they lock, end or lose their connection at any moment.
- [x] A second device can join with the password or recovery code and end up with the same journal
  - Built: in setup, or in the settings if the device has a journal of its own, which is then added to the first (see Flows). Tried with whole copies of the app that share a folder in memory, also by way of Drive’s own requests, and in an emulator with a journal that M4 had made.
- [x] The two-device test plan below passes
  - Built: all 14 cases pass automatically, in `test/sync/two_devices_test.dart`. By hand, on the phone and the Mac with a real Drive, joining (case 1) and writing on either one have worked. The user settled for that on Dec 29, 2026, as the automatic tests cover the rest.

### M6. Release for personal use

- [x] Signed Android release build installed from a local APK
  - Built: `tool/android_key.sh` makes a signing key outside the repo, and without it a release build fails at once. The app on the phone was signed with the debug key of the Mac until then, and Android only takes an update by another key if the old one vouches for it. So on Dec 29, 2026 the phone got two builds in a row: one that carries both keys, and then an ordinary one. The very same files went over a copy of the app from the phone first, in emulators with Android 15 and 17 (the phone has 16) and with made-up entries. The journal, the password and the fingerprint came through each time. On the phone the user’s own entries did too, and sync works, with a second Android client at Google for the new key. The old key can’t sign an update any more. A debug build is an app of its own now, “Privatium debug”: when Android refuses an update, `flutter run` uninstalls the app and tries again, which would have deleted the journal.
- [x] macOS build that runs on the user’s Mac
  - Built: a release build that no other program can look into while it runs. Before, Xcode let debuggers in, also in a release build, and a small program of the same user could read the app’s memory. It is signed without an Apple account. Tried on the user’s Mac under another name first, with made-up entries: it opens a journal that a debug build made, and writes to it. Since Dec 29, 2026 it is in their Applications folder in place of the debug build. It opens their own journal, and sync works.
- [x] Privacy rules checked one by one, including a network capture showing only Google hosts, and the old Supabase project during an import from it
  - Checked: each rule, with the release builds. How, and what came of it, is in the table below. One thing was wrong and is fixed: an error that nothing caught was logged with its whole message, and one from the database quotes the values that it couldn’t save. While the user’s own Mac synced with the real Drive, the app connected to four addresses, all of them Google’s. The import was captured with a stand-in for the old project, as the real one waits until the user wants it (decided on Dec 29, 2026: that is enough).
- [x] A short README section on setup, the recovery code, and what happens if both password and code are lost

How each privacy rule was checked, in December 2026. On Android it was the release build in an emulator, and on macOS the release build under another name, with made-up entries. Only the last sync was a real one, and of that only the addresses were noted.

| Rule | How | What came of it |
| --- | --- | --- |
| No AI, no telemetry | Read the code and the list of packages, and searched the finished APK for addresses | Only Google’s, those in links to documentation, and the example address on the import page |
| Network, every day | Recorded every packet of the app during setup, writing and searching | None |
| Network, sync | Recorded the app’s Drive requests on Android with a made-up token, and the addresses that the Mac app connected to in a real sync | Only addresses that Google lists as its own |
| Network, import | Recorded an import from a stand-in for the old project | Only that stand-in, and nothing but reading. With a certificate that the device doesn’t trust, the app asked for nothing |
| Android screen | Took a screenshot and looked at the recent apps | Black, and blank |
| Android keyboard | Read what each text field asks of the keyboard | No learning in any of them, and no suggestions for passwords |
| macOS | Took a picture of the window in two ways, one of them ScreenCaptureKit | Empty both times, while a plain window next to it came out |
| Locked | Read how it locks, and ran the tests for it | Every open page is thrown away, and only the unlock screen is left |
| Backups | Asked Android for a backup of the app | Not allowed |
| Drive scope | Searched the code for scopes | Only drive.appdata |
| Metadata | Cases 10 and 14 of the test plan below | Pass |
| Logs | Searched the log and the files of the app for the words of the entries, also after errors on purpose | None, after the fix above |

`test/privacy_rules_test.dart` holds on to those that are a setting, so that a change to one of them doesn’t go unnoticed.

### After 1.0.0: the audit

[Issue 10](https://github.com/cnhy-nero-diskard/PrivatiumReworked/issues/10) went through the finished MVP. What came of it is in the sections above, and each has its tests:

- [x] Two copies of a device that make the same stamp keep both texts, also from files that version 1.0.0 has sealed (Hybrid logical clock, Merge rule)
- [x] An older snapshot is read too if it has something that the newest one lacks (Sync steps)
- [x] What can’t be saved when the journal locks is kept sealed, and saved after the next unlock (On each device)
- [x] A missing or empty database isn’t replaced by a new one without asking (On each device)
- [x] An import adds what was agreed to, and nothing else (Imports)
- [x] Word boundaries count when entries are compared, and an entry that was skipped can be looked at again (Imports)
- [x] Rows of a CSV file with the same words are all kept (Diaro CSV)
- [x] The auto-lock setting shows what is written, and says so if that fails
- [x] A debug build for macOS is an app of its own, “Privatium debug”, with a journal of its own
  - Checked with two builds under other names and made-up journals: the debug build got a folder of its own, and changing the tables and deleting the entries there left the file of the release build as it was.
- [x] At most 8 MiB are kept in memory to be sent after the journal locks (Sync steps)
- [x] GitHub builds the app for Android and macOS, and checks which app each build is
  - Built: Android on every push, in `.github/workflows/ci.yml`. macOS in `macos.yml`, for pull requests that change its project, the packages or the check itself, and by hand. It was on every push at first, but GitHub had no Mac to spare three times in a row on Dec 29, 2026, which made `main` look broken. Every push still tests that the debug build for macOS has an id of its own.

Version 1.0.1 has all of this. While it was being prepared, one more thing turned up:

- [x] An entry can be deleted while a change to it comes in from another device. Until then, pressing Delete did nothing if that had happened while the question was on the screen.

### After 1.0.1: updates from inside the app

With [issue 6](https://github.com/cnhy-nero-diskard/PrivatiumReworked/issues/6), the Mac sends a new version through Google Drive, and the phone installs it. How that works is in the sections above, and the README says how to make a release. Before a real device got any of it, it was rehearsed with made-up journals:

- [x] Versions 1.0.1 and 1.1.0 can share a journal, and an update in Google Drive doesn’t disturb 1.0.1
  - Checked with the code of both versions, which took turns on the same files. 1.1.0 joined a journal that 1.0.1 had made, wrote in it, and sent a real APK. Then 1.0.1 went on for eight weeks, on its own device and on one that joined later: it wrote, synced, sent everything again and changed the password. All entries got to all devices without a problem. None of its 78 requests was about the update, whose files stayed as they were, byte for byte. Back in 1.1.0, the update was still there, and the devices with 1.0.1 were listed without a version.
- [x] An update gets from the Mac to a phone, and leaves the journal as it was
  - Rehearsed with release builds, in emulators with Android 15 and 17: a Mac app with an id of its own sent updates, and the app in the emulator went from 1.1.0 to a made-up 1.5.0. `tool/rehearsal/` puts a folder in the place of Google Drive, which a script carried from one to the other. The script also operated both apps. The one in the emulator found the update with its next sync, and downloaded nothing before someone had tapped “Update”. An entry that was written without a connection right before the install was still sent. Afterwards the fingerprint, the password and the recovery code opened the journal, all entries were there, and sync went on. The app said once what was new, also in the versions that had been skipped. The APK and Android’s part of the install were gone, and the Mac listed the phone with its new version.
- [x] What can go wrong with an update costs nothing but another try
  - Rehearsed in the same two emulators. After each of these, the journal opened with all entries, and an update still worked.

| What happened | What the app did |
| --- | --- |
| Someone came back from Android’s setting without allowing installs | Nothing was downloaded, and the update was offered as before |
| The app ended while that setting was open | It went on with the update after the next unlock |
| The connection was lost after 5 MB | It said so, and went on after 5 MB |
| The journal locked after 14 MB | It went on by itself after the next unlock |
| An even newer version was sent | It deleted the older APK, and offered the newer one |
| There was no room for the download, or later for the install | It said so |
| The APK was damaged, another app, signed with another key, or not newer than the installed one | It said which of these it was and deleted it. Android never got to see it |
| Someone answered Android’s question with no | The unlock screen said that nothing was installed, and nothing started again by itself |
| Someone left the question open and unlocked the journal | The install was taken back. Answering with yes after that did nothing |
| The app ended while the question was open (only tried on Android 17) | The install was given up at the next start |
| Play Protect stopped it (only on Android 17, as the other emulator has no Google Play) | It said that the update was blocked, and what Play Protect may have to do with it |

The rehearsal has also changed two things. Android calls it cancelled when Play Protect stops an install, and so did the app. And Android takes its question away when someone comes back by the app’s icon, so the unlock screen now says what to do then. In Play Protect’s own question, “Scan app” wasn’t tried, as it sends the app to Google.

A review after that found five small things, none of which could cost an entry ([issue 17](https://github.com/cnhy-nero-diskard/PrivatiumReworked/issues/17)). Version 1.1.1 has them fixed:

- [x] If the APK in Google Drive is gone or damaged, the same one can be sent again (Drive layout)
- [x] An update that needs a newer Android than the one on the phone isn’t downloaded
- [x] The folder of another journal gets no update, and the one in there isn’t taken for a damaged one (Sync steps)
- [x] The keys to lock the journal also count while it is being saved for an install
- [x] The copy from before an upgrade goes after 30 days, also if the clock was ahead when it was made (On each device)

This was rehearsed too, in the emulator with Android 17. 1.1.0, built from its tag, got 1.1.1 from inside the app, and 1.1.1 got a made-up 1.2.0. Each time, the entry from before was still there. An update for an Android that doesn’t exist yet was refused before the download. When the APK was gone from the folder, the download went on by itself once it was back.

Version 1.1.1 was then the first one to go this way for real, on Dec 30, 2026, through the real Google Drive and onto a real phone. The journal, the password, the fingerprint and sync came through.

## Two-device sync test plan

Every case runs automatically, with two app instances sharing the in-memory storage adapter. By hand, on the Android phone and the Mac with a real Drive, it is only joining and writing on either one, which the devices themselves have a part in (decided on Dec 29, 2026). A case passes when both devices show the same journal and no text is lost.

| # | Case | Steps | Expected |
| --- | --- | --- | --- |
| 1 | Join | A has 200 entries. B signs in and unlocks with the password | B shows all 200, tags and folders included |
| 2 | Join by recovery code | Same as 1, unlocking with the recovery code | Same as 1 |
| 3 | Offline edits, different entries | Both offline. A edits entry 1, B edits entry 2, then both sync | Both edits on both devices |
| 4 | Offline edits, same entry | Both offline, both edit entry 1, A edits later, then both sync | A’s text wins and B’s text survives as a conflict copy, on both |
| 5 | Delete vs edit | A deletes entry 1, B edits it later, then both sync | The later change wins on both |
| 6 | Same tag made twice | Both offline, both create tag “work”, then sync | One “work” tag on both, all entries pointing at it |
| 7 | Wrong clock | B’s clock set 2 hours ahead, then both edit entry 1 | Clock warning on A; the result matches the HLC order on both |
| 8 | Interrupted upload | Kill A during a push, then reopen | No lost or doubled changes; the outbox retries |
| 9 | Missing file | Delete one ops file from Drive by test hook | B stops at the gap for A and says so; nothing is skipped |
| 10 | Tampered or renamed file | Flip a byte, or swap two ops file names | The file is rejected with an error; nothing is applied |
| 11 | Password change | A changes the password, B is still unlocked | B keeps working; B’s next fresh unlock needs the new password |
| 12 | Snapshot start | 600 ops files exist. C joins | C starts from the snapshot and matches A and B |
| 13 | Import then sync | A imports a Diaro CSV of 1,000 entries and syncs | B gets all 1,000, with tags, folders and dates unchanged |
| 14 | Size privacy | Compare file sizes for a one-word entry and a 2,000-word entry | Both land in a size bucket; neither reveals its exact length |

## Open questions

- [ ] **Recovery code:** assumed yes (24 words, shown once). Confirm.
- [x] **Sync timing:** on open, on leaving the app, and a Sync button.
- [x] **Google sign-in setup:** the user has created a Google Cloud project in Personal mode, with an OAuth client for Android and one of the type Desktop app for macOS. In Personal mode only the account that made the project can sign in. It needs no verification, shows no warning, and sign-in doesn’t expire after 7 days. It can’t be changed later: to share the app, it takes another project, whose app folder starts out empty.
- [x] **Sign-in method:** Google Play services on Android, and the browser with a loopback redirect on macOS. Both ask for nothing but drive.appdata. The google\_sign\_in package needs an Apple signing identity on macOS, and Google doesn’t allow the browser way on Android any more.
- [ ] **Auto-lock default:** 5 minutes assumed.
- [x] **Conflict copies:** the losing text is kept as a “(conflict copy)” entry.
- [ ] **macOS signing:** an unsigned or self-signed build runs on the user’s own Mac. Notarizing needs a paid Apple Developer account, so leave it out unless the app is shared.
- [x] **Old data size:** how many entries are in the old Supabase project? This decides whether the old-Privatium import needs to run in pages. It always does: Supabase answers with 1,000 rows at most.
- [x] **Diaro format:** CSV is assumed. Check whether the user also has Diaro’s own backup files that should be read. They do, so the app reads both.
- [ ] **Drive storage:** the app folder counts against the user’s normal Drive quota (15 GB free). A text-only journal is a few MB, so this should stay effectively free.

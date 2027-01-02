# Spec Delta

## MODIFIED Requirements

### Requirement: A download goes on from where it stopped

After a lost connection, a lock or the end of the app, a download that wasn't cancelled SHALL go on from what is already there. It SHALL do so with the next sync, or when someone tries again. If it comes from GitHub, it SHALL do so after the next unlock in place of the next sync.

#### Scenario: The connection is lost

- **WHEN** the connection is lost halfway, and someone tries again once it is back
- **THEN** only the missing part is downloaded

#### Scenario: The journal locks

- **WHEN** the journal locks during a download, and someone unlocks it later
- **THEN** the download goes on by itself, from where it was

#### Scenario: The APK is gone from the folder

- **WHEN** the folder has the note of an update, but not its APK any more
- **THEN** the app says so, and that it may have to be sent again from the Mac
- **AND** once it is there again, the download goes on by itself with the next sync

#### Scenario: A newer update in the meantime

- **WHEN** an even newer version is sent before the download is done
- **THEN** what has arrived of the older one is deleted, and the newer one is offered

#### Scenario: The Mac sends it in the meantime

- **WHEN** a part has arrived from GitHub, and then the Mac sends the same APK through Google Drive
- **THEN** the rest comes from Google Drive, and nothing is downloaded twice

## ADDED Requirements

### Requirement: An update from GitHub is checked like any other

An update from GitHub SHALL only be downloaded after a tap, and SHALL pass the same checks as one from Google Drive before Android gets it. Where the app says what to do about a problem with it, that MUST work without sending anything from the Mac.

#### Scenario: Another signing key

- **WHEN** the APK of a release on GitHub is signed with a key that isn't the one of the installed app
- **THEN** it is deleted, Android never sees it, and the app says not to uninstall Privatium for it

#### Scenario: A damaged APK

- **WHEN** what has arrived from GitHub doesn't have the checksum from the note of the release
- **THEN** it is deleted, and the app offers to download it again

#### Scenario: The release is gone

- **WHEN** the release was taken down before the APK has arrived
- **THEN** the app says that it isn't on GitHub any more, and asks GitHub again for the newest one

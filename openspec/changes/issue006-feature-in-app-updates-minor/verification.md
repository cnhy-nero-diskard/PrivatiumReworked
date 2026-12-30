# What shows that the specs are met

Each scenario of this change, and the test that shows it. "Rehearsed" means that it was tried with release builds in emulators with Android 15 and 17 and with a Mac app, as noted in `docs/MVP_PLAN.md` under "After 1.0.1: updates from inside the app". Names of tests are cut to their file:

| Short | File |
| --- | --- |
| release | `test/release_test.dart` |
| apk, app_installer, changelog, update_download, update_note, update_sender, updater | `test/updates/` |
| journal_copy | `test/vault/journal_copy_test.dart` |
| sync, sync_engine, sync_files | `test/sync/` |
| update page, sync page, settings page, unlock page | `test/screens/` |
| privacy_rules | `test/privacy_rules_test.dart` |

## app-releases

| Scenario | Shown by |
| --- | --- |
| Something isn't committed | release: "it stops if something is not committed" |
| Something isn't merged | release: "it stops if GitHub has something else on main" |
| Another branch | release: "it stops on another branch" |
| The build number wasn't raised | release: "it stops if the build number is not higher than all before" |
| Nothing says what's new | release: "it stops if nothing says what is new" |
| A test fails | release: "it stops at the first check or build that fails" |
| Everything is right | release: "a release is kept and tagged, on this Mac only". Also run for real in a clone, with a made-up signing key |
| Another signing key | release: "it stops if it is signed with another key than the last release". Also run for real in a clone |
| There is no earlier release to compare with | release: "without an earlier release, it asks about the key". Also run for real in a clone |
| After a release | release: "a release is kept and tagged, on this Mac only" |
| The build folder is emptied | release: "a release is kept and tagged, on this Mac only" |
| Sending an update | update page: "it is shown first, and there in the end". Rehearsed |
| Changing one's mind | update page: "someone can change their mind"; update_sender: "nor if someone changes their mind" |
| Sync is off | update page: "there is no way without sync" |
| A debug build | update_sender: "a debug build is another app"; update page: "only a newer version of this app will do" |
| Sent before | update_sender: "only a higher build number can be sent"; update page: "the same file goes again if it has to" |
| Not a higher build number | update_sender: "only a higher build number can be sent"; update page: "only a newer version of this app will do" |
| The last APK is gone or damaged | update_sender: "the same one goes again if its APK is gone or damaged"; updater: "a download works again once the Mac has sent the same once more"; update page: "the same file goes again if it has to" |
| The last note is damaged | update_sender: "the same one goes again if the note is damaged" |
| Another journal has taken the folder | updater: "with another journal in the same Google Drive, its folder gets none of the updates from here"; update page: "another journal in the folder gets none" |
| Only a note of another journal | update_sender: "the update of another journal stays as it is" |
| What another journal has left in this one's folder | updater: "with another journal in the same Google Drive, what that has left here can be replaced"; sync_engine: "has to be sent again if another journal has replaced it" |
| The connection is lost halfway | update_sender: "without a connection, nobody hears of it"; update page: "a lost connection takes another try" |
| The file changes while it is being sent | update_sender: "a file that changes on the way is not what was shown"; update page: "it has to stay the file that was shown" |
| A folder with a journal in it | update_sender: "the older ones go and nothing else". Rehearsed |
| Cleaning up fails | update_sender: "the older ones go or else the next time" |
| Someone looks at the folder without the key | update_note: "and those of today have the same in them" |
| A debug build on the Mac | update page: "is not for a debug build" |

## journal-upgrades

| Scenario | Shown by |
| --- | --- |
| A version with new tables | journal_copy: "a journal with version 3 of the tables is copied"; "in the place of the journal it opens, and has everything from before the upgrade" |
| A version without new tables | journal_copy: "there is none without an upgrade" |
| The storage is full | journal_copy: "without a copy, nothing is changed"; unlock page: "says so if the journal cannot be copied for an upgrade" |
| Trying again | journal_copy: "without a copy, nothing is changed"; unlock page: "says so if the journal cannot be copied for an upgrade" |
| Cut off while copying | journal_copy: "one that was cut off is not used" |
| Reading the copy without the key | journal_copy: "the copy takes the key too" |
| Syncing | journal_copy: "it is never sent anywhere" |
| A month later | journal_copy: "it is deleted at the first unlock after 30 days" |
| The clock was ahead | journal_copy: "it goes after 30 days although the clock was ahead"; "but not before that, and its name says both days" |
| The clock is behind for a while | journal_copy: "it is deleted at the first unlock after 30 days" |
| Two upgrades in a row | journal_copy: "another upgrade puts a new one in the place of journal.v2.2026-12-20.db" |
| The journal becomes part of another one | journal_copy: "it is deleted when the journal joins another" |
| Going back | journal_copy: "in the place of the journal it gets back what was synced since" |

## update-discovery

| Scenario | Shown by |
| --- | --- |
| Opening the settings | settings page: "the version of the app is shown with its build number". Rehearsed |
| A newer version was sent | sync: "an update shows here at once, and elsewhere after a sync"; update page: "on the home page a newer version is offered, and the entries stay". Rehearsed |
| Nothing has changed | sync_engine: "its note is read once" |
| The update files are gone | sync_engine: "is forgotten when it is gone" |
| A damaged note | sync_engine: "holds nothing up if its note is damaged"; updater: "if nobody can read what was sent, it says so"; settings page: "whether there is an update is always there" |
| The note of another journal | sync_engine: "is none if another journal has the folder"; updater: "with another journal in the same Google Drive, its folder gets none of the updates from here" |
| A newer keyring | sync_engine: "is found if only that one can read the keyring" |
| A newer format | sync_engine: "is found if only that one can read the changes"; sync page: "leads to the update" |
| A note with more in it | update_note: "what a later version adds is ignored" |
| The sync format gets a new version | update_note: "the first note there was can always be read"; "and those of today have the same in them" |
| The same version or an older one | updater: "the same version is no update, and neither is an older one" |
| There is an update | update page: "on the home page a newer version is offered, and the entries stay". Rehearsed |
| Later | update page: "on the home page it can wait for a week" |
| Another one after that | update page: "on the home page but an even newer one does not wait with it" |
| An update is available | settings page: "whether there is an update is always there" |
| Sync is off | settings page: "whether there is an update is always there"; updater: "without sync, nobody knows" |
| The update is there | sync page: "leads to the update" |
| No update was sent yet | sync page: "or says how to send one"; update page: "its page also says what to do if there is none" |
| An older app on the phone | unlock page: "says when a newer version has changed the journal" |
| Right after sending an update | update page: "it is shown first, and there in the end"; "a Mac says that it is behind, and how it is replaced". Rehearsed |
| The phone was updated | sync_engine: "is sent again after an update, and read by the others"; sync page: "it shows which version each device has". Rehearsed |
| A device without the updater | sync_files: "did not say its version up to 1.0.1"; sync page: "it shows which version each device has". Tried with the code of 1.0.1 |
| An update in the folder of an older device | Tried with the code of 1.0.1 |
| Which hosts are used | privacy_rules: "the code names no other host than those sync needs" |
| "Privatium debug" in the same folder | update page: "on the home page a debug build says nothing"; updater: "a build that takes no part in it knows nothing"; settings page: "whether there is an update is no question for a debug build" |

## update-installation

| Scenario | Shown by |
| --- | --- |
| An update is noticed | updater: "a download only begins if someone wants it". Rehearsed |
| An update is wanted | update page: "it goes on by itself while someone is watching". Rehearsed |
| Android is too old | updater: "a download does not begin if this Android is too old for it"; update page: "it does not begin if this Android is too old"; apk: "a release build is what aapt2 says it is". Rehearsed |
| Cancelling | updater: "a download can be cancelled, and then it is as before"; update page: "it can be cancelled" |
| The connection is lost | update_download: "after a lost connection, only the rest is asked for"; update page: "without a connection, it can be tried again". Rehearsed |
| The journal locks | updater: "a download goes on after the journal was locked". Rehearsed |
| The APK is gone from the folder | updater: "a download works again once the Mac has sent the same once more". Rehearsed, but before the app had words of its own for it |
| A newer update in the meantime | updater: "a download ends if there is an even newer version"; update_download: "nor of an older version". Rehearsed |
| A damaged APK | update_download: "anything else than what the note says is deleted"; update page: "something else than what was sent is no update"; updater: "a download works again once the Mac has sent the same once more". Rehearsed |
| Another app | Rehearsed, as only Android can tell. What the app then says, update page: "the journal stays open if the APK is otherApp" |
| Another signing key | Rehearsed, as only Android can tell. What the app then says, update page: "the journal stays open if the APK is otherKey" |
| Not a newer version | Rehearsed, as only Android can tell. What the app then says, update page: "the journal stays open if the APK is otherBuild" |
| Android closes the app | updater: "it goes on after Android has ended the app for that". Rehearsed |
| Someone says no | updater: "it is as before if someone says no"; update page: "Android has to allow it first". Rehearsed |
| An entry is still open | update page: "an open entry is saved and sent first" |
| The other devices are behind | update page: "an open entry is saved and sent first"; "it does not wait long for what is being sent". Rehearsed |
| The storage is full | update page: "nothing is, if an entry cannot be saved" |
| Changes that are only in memory | update page: "nothing is, if changes are only in memory" |
| Someone wants to lock the journal meanwhile | update page: "it stays locked for who has pressed the keys" |
| Unlocking instead of answering | update page: "unlocking takes it back, whatever Android says later". Rehearsed |
| Writing in the meantime | update page: "it waits for a tap if they have left the page" |
| Cancelled | update page: "it says so if Android answers cancelled". Rehearsed |
| No space | update page: "a full storage is what it says"; "it says so if Android answers noSpace". Rehearsed |
| Play Protect says no | app_installer: "it hears why Android has not installed one"; update page: "it says so if Android answers blocked". Rehearsed on Android 17, where the emulator has Google Play |
| The developer isn't verified | app_installer: "it hears why Android has not installed one"; update page: "it says so if Android answers unverified" |
| A reason that the app doesn't know | app_installer: "it hears why Android has not installed one"; update page: "it says so if Android answers other" |
| The first start after an update | Rehearsed |
| After an update | updater: "after an update it says once what is new"; update page: "after an update the home page says once what is new". Rehearsed |
| A version was skipped | updater: "what is new in a version that was skipped is there too"; update page: "it says that for each version that was skipped". Rehearsed |
| Nothing to compare with | updater: "there is nothing to compare a journal with at first"; update page: "a journal that is new to this says nothing" |
| After an update | updater: "its APK is gone before the journal is open"; "an install that never happened is given up". Rehearsed |
| A debug build on the phone | updater: "a download is nothing for a debug build"; update page: "on the home page a debug build says nothing" |
| Comparing the permissions | privacy_rules: "Android is asked for no more than the app needs" |

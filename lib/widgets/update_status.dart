import '../updates/updater.dart';

/// Whether there is an update, in a few words.
String updateStatus(Updater updater) {
  if (!updater.isConnected) return 'Updates come through sync, which is off';
  if (updater.update case final update?) {
    return 'Version ${update.version} is available';
  }
  if (updater.isUnreadable) {
    return "The last update can't be read, and has to be sent again";
  }
  return updater.isBehind ? 'Another device has a newer version' : 'Up to date';
}

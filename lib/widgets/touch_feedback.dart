import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Lets someone feel that they have chosen something, on a phone. Android leaves
/// it out if touch feedback is off in its settings. The choice itself never waits
/// for this, and always shows on screen too.
void selectionFeedback(BuildContext context) {
  if (Theme.of(context).platform == TargetPlatform.android) {
    HapticFeedback.selectionClick().ignore();
  }
}

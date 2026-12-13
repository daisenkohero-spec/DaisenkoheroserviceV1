import 'package:flutter/services.dart';

/// Mobile / default implementation (Android, iOS, desktop).
/// Desktop OS notifications aren't available without extra packages, so we
/// rely on the in-app banner + system alert sound + haptics.

void initAlerts() {}

void playBeep() {
  try {
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.heavyImpact();
  } catch (_) {}
}

void showDesktopNotification(String title, String body) {}

// Cross-platform "new booking" alert helpers.
//
// On web these call small helper functions defined in `web/index.html`
// (Web Audio beep + browser desktop notification). On Android/iOS they fall
// back to the system alert sound + haptics. No Cloud Functions / Blaze needed.
export 'alerts_stub.dart' if (dart.library.html) 'alerts_web.dart';

import 'dart:js_interop';

/// Web implementation — binds to helper functions defined on `window`
/// in web/index.html. Guarded so a missing function never crashes the app.

@JS('dhsRequestNotify')
external void _requestNotify();

@JS('dhsBeep')
external void _beep();

@JS('dhsNotify')
external void _notify(JSString title, JSString body);

void initAlerts() {
  try {
    _requestNotify();
  } catch (_) {}
}

void playBeep() {
  try {
    _beep();
  } catch (_) {}
}

void showDesktopNotification(String title, String body) {
  try {
    _notify(title.toJS, body.toJS);
  } catch (_) {}
}

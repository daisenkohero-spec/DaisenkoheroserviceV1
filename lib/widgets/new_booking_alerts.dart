import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../screens/dispatcher/bookings_inbox_screen.dart';
import '../utils/alerts.dart';

/// Invisible listener mounted in the Dispatcher screen. Watches the pending
/// `bookings` stream and, whenever a NEW customer booking arrives while the
/// app is open, fires an alert: beep + browser desktop notification (web) +
/// an in-app banner with a "ดูคำขอ" button. Works on the free (Spark) plan —
/// no Cloud Functions required.
///
/// Existing pending bookings at mount time are recorded silently (no alert);
/// only arrivals after that trigger the alert.
class NewBookingAlerts extends StatefulWidget {
  const NewBookingAlerts({super.key});

  @override
  State<NewBookingAlerts> createState() => _NewBookingAlertsState();
}

class _NewBookingAlertsState extends State<NewBookingAlerts> {
  StreamSubscription<QuerySnapshot>? _sub;
  final Set<String> _known = {};
  bool _initialized = false;

  static const _primary = Color(0xFF1E3A8A);

  @override
  void initState() {
    super.initState();
    initAlerts(); // request web notification permission (no-op on mobile)
    _sub = FirebaseFirestore.instance
        .collection('bookings')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen(_onData, onError: (_) {});
  }

  void _onData(QuerySnapshot snap) {
    final ids = snap.docs.map((d) => d.id).toSet();

    // First snapshot: remember what's already there, don't alert.
    if (!_initialized) {
      _known
        ..clear()
        ..addAll(ids);
      _initialized = true;
      return;
    }

    final newIds = ids.difference(_known);
    _known
      ..clear()
      ..addAll(ids);
    if (newIds.isEmpty) return;

    // Pick the newest arriving booking for the alert text.
    QueryDocumentSnapshot? newest;
    for (final d in snap.docs) {
      if (newIds.contains(d.id)) {
        newest = d;
        break;
      }
    }
    final data = newest?.data() as Map<String, dynamic>?;
    final customer = (data?['customer'] ?? 'ลูกค้า').toString();
    final service = (data?['serviceType'] ?? 'งานบริการ').toString();
    final urgent = (data?['priority'] ?? 'normal').toString() == 'urgent';

    _fireAlert(newIds.length, customer, service, urgent);
  }

  void _fireAlert(int count, String customer, String service, bool urgent) {
    playBeep();

    final title = urgent ? '🚨 งานด่วนใหม่!' : '🔔 มีจองใหม่จากลูกค้า';
    final body =
        count > 1 ? 'มีคำขอใหม่ $count รายการ' : '$service · $customer';

    showDesktopNotification(title, body);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: urgent ? Colors.red.shade700 : _primary,
        duration: const Duration(seconds: 10),
        content: Text(
          '$title\n$body',
          style: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 15, height: 1.4),
        ),
        action: SnackBarAction(
          label: 'ดูคำขอ',
          textColor: Colors.white,
          onPressed: () {
            if (!mounted) return;
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BookingsInboxScreen()),
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

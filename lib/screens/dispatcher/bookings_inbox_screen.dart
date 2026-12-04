import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/booking_model.dart';
import '../../models/technician_model.dart';
import '../../utils/geo.dart';

/// Dispatcher inbox of customer-submitted bookings (status `pending`).
/// Each card suggests the nearest active technicians (by home-base distance)
/// so the admin can assign a job in one tap.
class BookingsInboxScreen extends StatelessWidget {
  const BookingsInboxScreen({super.key});

  static const primary = Color(0xFF1E3A8A);
  static const bg = Color(0xFFF1F5F9);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: const Text('คำขอจากลูกค้า'),
      ),
      // Technicians first (to rank), then pending bookings.
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('technicians').snapshots(),
        builder: (context, techSnap) {
          final techs = <Technician>[];
          if (techSnap.hasData) {
            for (final d in techSnap.data!.docs) {
              techs.add(Technician.fromFirestore(
                  d.data() as Map<String, dynamic>, d.id));
            }
          }

          return StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('bookings')
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (context, bSnap) {
              if (bSnap.hasError) {
                return _msg('โหลดคำขอไม่สำเร็จ: ${bSnap.error}');
              }
              if (!bSnap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final bookings = bSnap.data!.docs
                  .map((d) => Booking.fromFirestore(
                      d.data() as Map<String, dynamic>, d.id))
                  .toList();
              // Urgent first, then newest first.
              bookings.sort((a, b) {
                if (a.isUrgent != b.isUrgent) return a.isUrgent ? -1 : 1;
                final at = a.createdAt ?? DateTime(2000);
                final bt = b.createdAt ?? DateTime(2000);
                return bt.compareTo(at);
              });

              if (bookings.isEmpty) {
                return _msg('ยังไม่มีคำขอใหม่จากลูกค้า');
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                itemCount: bookings.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) =>
                    _bookingCard(context, bookings[i], techs),
              );
            },
          );
        },
      ),
    );
  }

  Widget _bookingCard(
      BuildContext context, Booking b, List<Technician> techs) {
    final nearest = nearestTechnicians(b.lat, b.lng, techs).take(3).toList();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(
              color: b.isUrgent ? Colors.red : Colors.green, width: 4),
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${b.serviceType} · ${b.customer}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              if (b.isUrgent)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('ด่วน',
                      style: TextStyle(
                          color: Colors.red,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text('โทร ${b.phone}', style: const TextStyle(color: Colors.black54)),
          if (b.address.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(b.address,
                  style: const TextStyle(color: Colors.black45, fontSize: 13)),
            ),
          if (b.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('อาการ: ${b.note}',
                  style: const TextStyle(color: Colors.black45, fontSize: 13)),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _openMap(b.lat, b.lng),
              icon: const Icon(Icons.map, size: 18),
              label: const Text('เปิดแผนที่ตำแหน่งลูกค้า'),
            ),
          ),
          const Divider(height: 18),
          const Text('ช่างที่อยู่ใกล้ที่สุด',
              style: TextStyle(fontWeight: FontWeight.w700, color: primary)),
          const SizedBox(height: 6),
          if (nearest.isEmpty)
            const Text(
              'ยังไม่มีช่างที่ตั้งพิกัดประจำ — ไปตั้งพิกัดช่างก่อน (เมนูช่าง)',
              style: TextStyle(color: Colors.redAccent, fontSize: 13),
            )
          else
            ...nearest.map((td) => _techRow(context, b, td)),
        ],
      ),
    );
  }

  Widget _techRow(BuildContext context, Booking b, TechDistance td) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.engineering, size: 18, color: primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${td.tech.name}  ·  ${td.km.toStringAsFixed(1)} กม.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => _assign(context, b, td.tech),
            child: const Text('มอบให้ช่างนี้'),
          ),
        ],
      ),
    );
  }

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  String _fmt(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _assign(
      BuildContext context, Booking b, Technician tech) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final now = DateTime.now();
      final end = now.add(const Duration(hours: 2));
      final dateStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final jobRef =
          await FirebaseFirestore.instance.collection('jobs').add({
        'technicianId': tech.id,
        'customer': b.customer,
        'phone': b.phone,
        'service': b.serviceType,
        'serviceType': b.serviceType,
        'place': b.address,
        'location': b.address,
        'mapUrl': mapUrlFor(b.lat, b.lng),
        'lat': b.lat,
        'lng': b.lng,
        'customerNote': b.note,
        'note': b.note,
        'date': dateStr,
        'month': _months[now.month - 1],
        'start': _fmt(now),
        'end': _fmt(end),
        'startTime': Timestamp.fromDate(now),
        'endTime': Timestamp.fromDate(end),
        'createdAt': Timestamp.fromDate(now),
        'status': 'assigned',
        'notificationType': 'newJob',
        'priority': b.priority,
        'isNotificationRead': false,
      });

      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(b.id)
          .update({
        'status': 'assigned',
        'assignedTechnicianId': tech.id,
        'jobId': jobRef.id,
        'updatedAt': Timestamp.fromDate(now),
      });

      messenger.showSnackBar(
        SnackBar(content: Text('มอบงานให้ ${tech.name} แล้ว')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('มอบงานไม่สำเร็จ: $e')),
      );
    }
  }

  Future<void> _openMap(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _msg(String t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(t,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, height: 1.5)),
        ),
      );
}

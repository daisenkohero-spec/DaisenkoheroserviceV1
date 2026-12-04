import 'package:cloud_firestore/cloud_firestore.dart';

/// A customer-submitted service request (from the public booking page).
///
/// Created unauthenticated into `bookings/{id}` with status `pending`. The
/// dispatcher reviews it, picks the nearest technician, and converts it into a
/// `jobs/{id}` doc (then the booking is marked `assigned`).
class Booking {
  final String id;
  final String customer;
  final String phone;
  final String serviceType;
  final String note;
  final String address;
  final double lat;
  final double lng;
  final String priority; // normal / urgent
  final String status; // pending / assigned / cancelled
  final DateTime? createdAt;
  final String? assignedTechnicianId;
  final String? jobId;

  Booking({
    required this.id,
    required this.customer,
    required this.phone,
    required this.serviceType,
    required this.note,
    required this.address,
    required this.lat,
    required this.lng,
    required this.priority,
    required this.status,
    this.createdAt,
    this.assignedTechnicianId,
    this.jobId,
  });

  bool get isUrgent => priority == 'urgent';

  factory Booking.fromFirestore(Map<String, dynamic> j, String id) {
    double asDouble(dynamic v) => v == null ? 0 : (v as num).toDouble();
    return Booking(
      id: id,
      customer: (j['customer'] ?? '').toString(),
      phone: (j['phone'] ?? '').toString(),
      serviceType: (j['serviceType'] ?? '').toString(),
      note: (j['note'] ?? '').toString(),
      address: (j['address'] ?? '').toString(),
      lat: asDouble(j['lat']),
      lng: asDouble(j['lng']),
      priority: (j['priority'] ?? 'normal').toString(),
      status: (j['status'] ?? 'pending').toString(),
      createdAt: j['createdAt'] is Timestamp
          ? (j['createdAt'] as Timestamp).toDate()
          : null,
      assignedTechnicianId: j['assignedTechnicianId'] as String?,
      jobId: j['jobId'] as String?,
    );
  }
}

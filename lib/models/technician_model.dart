/// Technician profile used by the dispatcher for nearest-technician matching.
///
/// Extends the existing `technicians/{id}` doc (name/phone/authUid/status)
/// with a home-base location and an availability flag so the Dispatch engine
/// can rank who is closest to a customer's pinned location.
class Technician {
  final String id;
  final String name;
  final String phone;
  final String? authUid;
  final String status; // online / offline (presence — kept from existing doc)

  /// Home-base / service-zone coordinates. Null until an admin sets them.
  final double? baseLat;
  final double? baseLng;

  /// Whether this technician should be offered for new jobs.
  final bool active;

  /// Optional coverage radius in km (informational for now).
  final double? serviceRadiusKm;

  Technician({
    required this.id,
    required this.name,
    required this.phone,
    this.authUid,
    this.status = 'offline',
    this.baseLat,
    this.baseLng,
    this.active = true,
    this.serviceRadiusKm,
  });

  bool get hasBase => baseLat != null && baseLng != null;

  factory Technician.fromFirestore(Map<String, dynamic> j, String id) {
    double? asDouble(dynamic v) => v == null ? null : (v as num).toDouble();
    return Technician(
      id: id,
      name: (j['name'] ?? '').toString(),
      phone: (j['phone'] ?? '').toString(),
      authUid: j['authUid'] as String?,
      status: (j['status'] ?? 'offline').toString(),
      baseLat: asDouble(j['baseLat']),
      baseLng: asDouble(j['baseLng']),
      // Treat missing `active` as true so existing technicians stay eligible.
      active: j['active'] == null ? true : (j['active'] == true),
      serviceRadiusKm: asDouble(j['serviceRadiusKm']),
    );
  }
}

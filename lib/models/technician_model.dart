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

  // ===== Qualification (Phase 1 — feeds Dispatch matching, see §5) =====

  /// Skill keys this technician can do (see kTechSkills), e.g. ['clean','repair'].
  final List<String> skills;

  /// Service-area names the technician covers, e.g. ['ธัญบุรี','รังสิต'].
  final List<String> serviceAreas;

  /// Training level key (see kAcademyLevels). Null == not yet trained.
  final String? academyLevel;

  /// Free-text certifications / courses the technician holds.
  final List<String> certifications;

  // ===== Performance (populated over time; shown read-only) =====
  final double? ratingAvg;
  final int completedCount;
  final int reworkCount;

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
    this.skills = const [],
    this.serviceAreas = const [],
    this.academyLevel,
    this.certifications = const [],
    this.ratingAvg,
    this.completedCount = 0,
    this.reworkCount = 0,
  });

  bool get hasBase => baseLat != null && baseLng != null;

  /// True once the technician has passed at least Daisenko Hero Academy.
  bool get isTrained =>
      academyLevel != null && academyLevel != 'none' && academyLevel!.isNotEmpty;

  factory Technician.fromFirestore(Map<String, dynamic> j, String id) {
    double? asDouble(dynamic v) => v == null ? null : (v as num).toDouble();
    List<String> asList(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : const <String>[];
    int asInt(dynamic v) => v is num ? v.toInt() : 0;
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
      skills: asList(j['skills']),
      serviceAreas: asList(j['serviceAreas']),
      academyLevel: j['academyLevel'] as String?,
      certifications: asList(j['certifications']),
      ratingAvg: asDouble(j['ratingAvg']),
      completedCount: asInt(j['completedCount']),
      reworkCount: asInt(j['reworkCount']),
    );
  }
}

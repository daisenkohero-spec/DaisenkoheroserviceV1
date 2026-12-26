import '../models/technician_model.dart';
import '../models/technician_vocab.dart';

/// Pure matching logic for the dispatcher (FSM_PLATFORM_DESIGN.md §5).
///
/// Given a job's requirements and the current technician roster + the day's
/// existing jobs, it ranks technicians: who CAN take the job (passes the
/// mandatory gates) and, among them, who is the best fit (a 0–100 score with
/// plain-Thai reasons). It computes nothing over the network — the caller
/// passes in data it already streams — so it is easy to test and fast.

/// What a single job needs, to match against technicians.
class DispatchCriteria {
  final String? skillKey; // e.g. 'clean' (see kTechSkills); null = unspecified
  final String area; // e.g. 'ธัญบุรี'
  final String date; // 'YYYY-MM-DD' (to scope the day's workload/conflicts)
  final int startMin; // minutes from midnight
  final int endMin;

  const DispatchCriteria({
    required this.skillKey,
    required this.area,
    required this.date,
    required this.startMin,
    required this.endMin,
  });
}

/// One technician scored against a job.
class TechMatch {
  final Technician tech;
  final bool eligible; // passed every mandatory gate
  final int score; // 0–100 (meaningful only when eligible)
  final List<String> reasons; // positives, shown on the suggestion card
  final List<String> blockers; // why not eligible (shown greyed)
  final int jobsToday;

  const TechMatch({
    required this.tech,
    required this.eligible,
    required this.score,
    required this.reasons,
    required this.blockers,
    required this.jobsToday,
  });
}

class DispatchService {
  /// Rank [techs] for a job described by [c]. [dayJobs] is every job already
  /// on the board for [c.date] (maps straight from Firestore docs: needs
  /// `technicianId`, `date`, `start`, `end`, `status`).
  static List<TechMatch> rank({
    required List<Technician> techs,
    required DispatchCriteria c,
    required List<Map<String, dynamic>> dayJobs,
  }) {
    final matches = techs.map((t) => _score(t, c, dayJobs)).toList();

    matches.sort((a, b) {
      // Eligible first, then by score desc, then name.
      if (a.eligible != b.eligible) return a.eligible ? -1 : 1;
      if (a.eligible && b.eligible && a.score != b.score) {
        return b.score.compareTo(a.score);
      }
      return a.tech.name.compareTo(b.tech.name);
    });
    return matches;
  }

  static TechMatch _score(
    Technician t,
    DispatchCriteria c,
    List<Map<String, dynamic>> dayJobs,
  ) {
    final blockers = <String>[];
    final reasons = <String>[];

    // --- the day's jobs for this technician (not cancelled) ---
    final mine = dayJobs.where((j) {
      final sameTech = (j['technicianId'] ?? '') == t.id;
      final notCancelled = (j['status'] ?? '') != 'cancelled';
      final sameDate = (j['date'] ?? '') == c.date;
      return sameTech && notCancelled && sameDate;
    }).toList();
    final jobsToday = mine.length;

    // ===== MANDATORY GATES =====
    if (!t.active) blockers.add('พักงาน / ยังไม่อนุมัติ');

    if (!t.isTrained) {
      blockers.add('ยังไม่ผ่านอบรม (ควรผ่าน Daikin L1 ก่อน)');
    }

    if (c.skillKey != null && !t.skills.contains(c.skillKey)) {
      blockers.add('ไม่มีทักษะ "${skillLabel(c.skillKey!)}"');
    }

    // Area: a hard gate only when the technician HAS declared areas and this
    // one isn't among them. A technician with no areas set is allowed through
    // but flagged, so newly-added staff still surface.
    final hasAreas = t.serviceAreas.isNotEmpty;
    final coversArea = hasAreas && _areaMatches(t.serviceAreas, c.area);
    if (hasAreas && c.area.trim().isNotEmpty && !coversArea) {
      blockers.add('ไม่ครอบคลุมพื้นที่ "${c.area}"');
    }

    // Time clash with an existing job that day.
    final clash = _timeClash(mine, c);
    if (clash != null) blockers.add('คิวชนเวลา $clash');

    final eligible = blockers.isEmpty;

    // ===== SCORE (only meaningful when eligible) =====
    // Skill match (30)
    double score = 30;
    if (c.skillKey != null) reasons.add('ตรงทักษะ ${skillLabel(c.skillKey!)}');

    // Rating / experience (max 25)
    if (t.ratingAvg != null) {
      score += (t.ratingAvg!.clamp(0, 5) / 5) * 25;
      reasons.add('⭐ ${t.ratingAvg!.toStringAsFixed(1)}');
    } else {
      score += 15; // neutral for a technician without reviews yet
      if (t.completedCount > 0) reasons.add('งานสำเร็จ ${t.completedCount} ครั้ง');
    }

    // Availability / workload (max 25): fewer jobs today = higher
    final availability = (25 - jobsToday * 6).clamp(2, 25).toDouble();
    score += availability;
    reasons.add(jobsToday == 0 ? 'ว่างทั้งวัน' : 'มีงานวันนี้ $jobsToday งาน');

    // Area coverage (max 20)
    if (coversArea) {
      score += 20;
      reasons.add('พื้นที่ ${c.area} ✓');
    } else if (!hasAreas) {
      score += 10;
      reasons.add('ยังไม่ระบุพื้นที่ (ควรตั้งในโปรไฟล์)');
    }

    // Rework penalty (max −10)
    if (t.reworkCount > 0) {
      score -= (t.reworkCount * 2).clamp(0, 10);
    }

    final finalScore = score.round().clamp(0, 100);

    return TechMatch(
      tech: t,
      eligible: eligible,
      score: finalScore,
      reasons: reasons,
      blockers: blockers,
      jobsToday: jobsToday,
    );
  }

  /// Case-insensitive, trimmed, substring-tolerant area match
  /// (so "ธัญบุรี" matches "อ.ธัญบุรี" and vice versa).
  static bool _areaMatches(List<String> areas, String target) {
    final q = target.trim();
    if (q.isEmpty) return false;
    for (final a in areas) {
      final s = a.trim();
      if (s.isEmpty) continue;
      if (s == q || s.contains(q) || q.contains(s)) return true;
    }
    return false;
  }

  /// Returns the clashing "HH:MM-HH:MM" window, or null if the requested slot
  /// is free against the technician's jobs that day.
  static String? _timeClash(List<Map<String, dynamic>> mine, DispatchCriteria c) {
    for (final j in mine) {
      final s = _min(j['start']?.toString());
      final e = _min(j['end']?.toString());
      if (s == null || e == null) continue;
      // Overlap test: requested [startMin,endMin) vs existing [s,e)
      if (c.startMin < e && s < c.endMin) {
        return '${j['start']}-${j['end']}';
      }
    }
    return null;
  }

  static int? _min(String? hhmm) {
    if (hhmm == null) return null;
    final p = hhmm.split(':');
    if (p.length < 2) return null;
    final h = int.tryParse(p[0].trim());
    final m = int.tryParse(p[1].trim());
    if (h == null || m == null) return null;
    return h * 60 + m;
  }
}

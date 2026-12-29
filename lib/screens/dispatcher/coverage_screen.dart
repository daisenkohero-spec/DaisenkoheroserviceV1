import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/technician_model.dart';
import '../../models/technician_vocab.dart';

/// Admin view of technician coverage per service area (FSM §5 + the 1,000-tech
/// scaling plan). Shows which areas have enough ready technicians and which are
/// gaps, so the office knows where to recruit/train next — and it explains why
/// the Dispatch engine sometimes finds no eligible technician for an area.
class CoverageScreen extends StatelessWidget {
  const CoverageScreen({super.key});

  static const primary = Color(0xFF1E3A8A);
  static const bg = Color(0xFFF1F5F9);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: const Text('ความครอบคลุมพื้นที่'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('technicians').snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final techs = snap.data!.docs
              .map((d) =>
                  Technician.fromFirestore(d.data() as Map<String, dynamic>, d.id))
              .toList();

          final total = techs.length;
          final active = techs.where((t) => t.active).length;
          final trained = techs.where((t) => t.isTrained).length;
          final pending = techs.where((t) => !t.active).length;
          final noArea =
              techs.where((t) => t.serviceAreas.isEmpty).toList();

          // Build the area universe: common suggestions + every area any
          // technician actually serves.
          final areaSet = <String>{...kAreaSuggestions};
          for (final t in techs) {
            areaSet.addAll(t.serviceAreas.map((a) => a.trim()).where((a) => a.isNotEmpty));
          }

          // Per-area readiness = active AND trained technicians who cover it.
          final rows = areaSet.map((area) {
            final covering =
                techs.where((t) => _covers(t.serviceAreas, area)).toList();
            final ready = covering
                .where((t) => t.active && t.isTrained)
                .length;
            return _AreaRow(area: area, ready: ready, total: covering.length);
          }).toList()
            ..sort((a, b) {
              if (a.ready != b.ready) return a.ready.compareTo(b.ready);
              return a.area.compareTo(b.area);
            });

          final gaps = rows.where((r) => r.ready == 0).length;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _summaryGrid(total, active, trained, pending),
              const SizedBox(height: 16),
              if (noArea.isNotEmpty) _noAreaCard(noArea),
              if (noArea.isNotEmpty) const SizedBox(height: 16),
              Row(
                children: [
                  const Text('ความพร้อมรายพื้นที่',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  const Spacer(),
                  if (gaps > 0)
                    Text('ขาดช่าง $gaps พื้นที่',
                        style: const TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5)),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'นับเฉพาะช่างที่ "รับงานอยู่ + ผ่านอบรม" — คือช่างที่ระบบจับคู่งานให้ได้จริง',
                style: TextStyle(fontSize: 12, color: Colors.black45),
              ),
              const SizedBox(height: 10),
              ...rows.map(_areaTile),
              const SizedBox(height: 10),
              _legend(),
            ],
          );
        },
      ),
    );
  }

  // ===== widgets =====

  Widget _summaryGrid(int total, int active, int trained, int pending) {
    return Row(
      children: [
        _summaryCard('ช่างทั้งหมด', '$total', Icons.groups, primary),
        const SizedBox(width: 8),
        _summaryCard('รับงานอยู่', '$active', Icons.check_circle, Colors.green),
        const SizedBox(width: 8),
        _summaryCard('ผ่านอบรม', '$trained', Icons.school, Colors.blue),
        const SizedBox(width: 8),
        _summaryCard('รออนุมัติ', '$pending', Icons.hourglass_bottom,
            Colors.orange),
      ],
    );
  }

  Widget _summaryCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(value,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800)),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10.5, color: Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _noAreaCard(List<Technician> noArea) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCD34D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Color(0xFFB45309), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ช่าง ${noArea.length} คน ยังไม่ระบุพื้นที่',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'ช่างเหล่านี้จะไม่ถูกเสนอให้งานใด ๆ จนกว่าจะตั้งพื้นที่ในโปรไฟล์',
            style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
          ),
          const SizedBox(height: 6),
          Text(
            noArea.map((t) => t.name).join(' · '),
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF78350F)),
          ),
        ],
      ),
    );
  }

  Widget _areaTile(_AreaRow r) {
    final color = r.ready == 0
        ? Colors.redAccent
        : r.ready <= 2
            ? Colors.orange
            : Colors.green;
    final statusText = r.ready == 0
        ? 'ยังไม่มีช่างพร้อม'
        : 'พร้อม ${r.ready} คน';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(r.area,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 14.5)),
          ),
          Text(statusText,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w700, fontSize: 13)),
          if (r.total > r.ready) ...[
            const SizedBox(width: 8),
            Text('(ทั้งหมด ${r.total})',
                style:
                    const TextStyle(color: Colors.black38, fontSize: 11.5)),
          ],
        ],
      ),
    );
  }

  Widget _legend() {
    Widget dot(Color c, String t) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 10,
                height: 10,
                decoration:
                    BoxDecoration(color: c, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(t, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ],
        );
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        dot(Colors.redAccent, 'ขาดช่าง (0)'),
        dot(Colors.orange, 'บาง (1–2)'),
        dot(Colors.green, 'พร้อม (3+)'),
      ],
    );
  }

  /// Tolerant area match (same rule as the Dispatch engine).
  bool _covers(List<String> areas, String target) {
    final q = target.trim();
    if (q.isEmpty) return false;
    for (final a in areas) {
      final s = a.trim();
      if (s.isEmpty) continue;
      if (s == q || s.contains(q) || q.contains(s)) return true;
    }
    return false;
  }
}

class _AreaRow {
  final String area;
  final int ready; // active + trained technicians covering this area
  final int total; // all technicians covering it
  _AreaRow({required this.area, required this.ready, required this.total});
}

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/technician_model.dart';
import '../../models/technician_vocab.dart';

/// Admin screen to view & edit one technician's qualification profile:
/// skills, service areas, Academy level and certifications — the data the
/// Dispatch engine needs to match the right technician to each job
/// (see FSM_PLATFORM_DESIGN.md §5). Opened by tapping a technician in the list.
class TechnicianProfileScreen extends StatefulWidget {
  final Technician tech;
  const TechnicianProfileScreen({super.key, required this.tech});

  @override
  State<TechnicianProfileScreen> createState() =>
      _TechnicianProfileScreenState();
}

class _TechnicianProfileScreenState extends State<TechnicianProfileScreen> {
  static const primary = Color(0xFF1E3A8A);
  static const bg = Color(0xFFF1F5F9);

  late Set<String> _skills;
  late List<String> _areas;
  late String _academyLevel;
  late List<String> _certs;

  final _areaCtrl = TextEditingController();
  final _certCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _skills = widget.tech.skills.toSet();
    _areas = List<String>.from(widget.tech.serviceAreas);
    _academyLevel = widget.tech.academyLevel ?? 'none';
    _certs = List<String>.from(widget.tech.certifications);
  }

  @override
  void dispose() {
    _areaCtrl.dispose();
    _certCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('technicians')
          .doc(widget.tech.id)
          .update({
            'skills': _skills.toList(),
            'serviceAreas': _areas,
            'academyLevel': _academyLevel,
            'certifications': _certs,
            'updatedAt': FieldValue.serverTimestamp(),
          });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('บันทึกคุณสมบัติช่างเรียบร้อย')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
    }
  }

  void _addArea(String raw) {
    final a = raw.trim();
    if (a.isEmpty || _areas.contains(a)) return;
    setState(() => _areas.add(a));
    _areaCtrl.clear();
  }

  void _addCert(String raw) {
    final c = raw.trim();
    if (c.isEmpty || _certs.contains(c)) return;
    setState(() => _certs.add(c));
    _certCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tech;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: Text(t.name.isEmpty ? 'โปรไฟล์ช่าง' : t.name),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _headerCard(t),
          const SizedBox(height: 16),
          _statsCard(t),
          const SizedBox(height: 16),
          _sectionTitle('ทักษะงานที่รับได้', Icons.handyman),
          _skillsSection(),
          const SizedBox(height: 16),
          _sectionTitle('ระดับการอบรม / ใบรับรอง', Icons.school),
          _academySection(),
          const SizedBox(height: 16),
          _sectionTitle('พื้นที่ให้บริการ', Icons.map),
          _areasSection(),
          const SizedBox(height: 16),
          _sectionTitle('ใบรับรอง / คอร์สที่ผ่าน', Icons.verified),
          _certsSection(),
          const SizedBox(height: 28),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save),
              label: Text(
                _saving ? 'กำลังบันทึก...' : 'บันทึกคุณสมบัติ',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      ),
    );
  }

  // ===================== SECTIONS =====================

  Widget _headerCard(Technician t) {
    return _card(
      Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: primary.withValues(alpha: 0.1),
            child: const Icon(Icons.engineering, color: primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                Text(t.phone, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _pill(
                      t.active ? 'รับงานอยู่' : 'ยังไม่อนุมัติ',
                      t.active ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 6),
                    _pill(
                      t.hasBase ? 'มีพิกัดประจำ' : 'ยังไม่ตั้งพิกัด',
                      t.hasBase ? primary : Colors.redAccent,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statsCard(Technician t) {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('สถิติผลงาน',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FutureBuilder<int?>(
                  future: _completedCount(t.id),
                  builder: (_, snap) {
                    final v = snap.connectionState == ConnectionState.waiting
                        ? '…'
                        : (snap.data?.toString() ?? '${t.completedCount}');
                    return _stat('งานสำเร็จ', v, Icons.check_circle,
                        Colors.green);
                  },
                ),
              ),
              Expanded(
                child: _stat(
                  'คะแนนรีวิว',
                  t.ratingAvg == null ? '—' : t.ratingAvg!.toStringAsFixed(1),
                  Icons.star,
                  Colors.amber.shade700,
                ),
              ),
              Expanded(
                child: _stat('งานต้องแก้', '${t.reworkCount}',
                    Icons.build_circle, Colors.redAccent),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'คะแนนรีวิว / งานต้องแก้ จะเริ่มมีข้อมูลเมื่อเปิดระบบรีวิวลูกค้า',
            style: TextStyle(fontSize: 11, color: Colors.black38),
          ),
        ],
      ),
    );
  }

  Widget _skillsSection() {
    return _card(
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: kTechSkills.entries.map((e) {
          final selected = _skills.contains(e.key);
          return FilterChip(
            label: Text(e.value),
            selected: selected,
            selectedColor: primary.withValues(alpha: 0.15),
            checkmarkColor: primary,
            onSelected: (v) => setState(() {
              if (v) {
                _skills.add(e.key);
              } else {
                _skills.remove(e.key);
              }
            }),
          );
        }).toList(),
      ),
    );
  }

  Widget _academySection() {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: kAcademyLevels.entries.map((e) {
              return ChoiceChip(
                label: Text(e.value),
                selected: _academyLevel == e.key,
                selectedColor: primary.withValues(alpha: 0.15),
                onSelected: (_) => setState(() => _academyLevel = e.key),
              );
            }).toList(),
          ),
          if (_academyLevel == 'none') ...[
            const SizedBox(height: 8),
            Row(
              children: const [
                Icon(Icons.info_outline,
                    size: 15, color: Colors.deepOrange),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'ช่างควรผ่าน Daisenko Hero Academy (Daikin Level 1) ก่อนรับงานจริง',
                    style: TextStyle(fontSize: 12, color: Colors.deepOrange),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _areasSection() {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_areas.isEmpty)
            const Text('ยังไม่ได้กำหนดพื้นที่ให้บริการ',
                style: TextStyle(color: Colors.black45, fontSize: 13))
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _areas
                  .map((a) => Chip(
                        label: Text(a),
                        onDeleted: () => setState(() => _areas.remove(a)),
                      ))
                  .toList(),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _areaCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'พิมพ์ชื่อพื้นที่ เช่น ธัญบุรี',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: _addArea,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: primary),
                icon: const Icon(Icons.add),
                onPressed: () => _addArea(_areaCtrl.text),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('เพิ่มเร็ว:',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: kAreaSuggestions
                .where((a) => !_areas.contains(a))
                .map((a) => ActionChip(
                      label: Text(a, style: const TextStyle(fontSize: 12.5)),
                      onPressed: () => _addArea(a),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _certsSection() {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_certs.isEmpty)
            const Text('ยังไม่มีใบรับรองที่บันทึกไว้',
                style: TextStyle(color: Colors.black45, fontSize: 13))
          else
            Column(
              children: _certs
                  .map((c) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.verified,
                            color: Colors.green, size: 20),
                        title: Text(c, style: const TextStyle(fontSize: 14)),
                        trailing: IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _certs.remove(c)),
                        ),
                      ))
                  .toList(),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _certCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'เช่น ใบรับรอง Daikin Level 1',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: _addCert,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: primary),
                icon: const Icon(Icons.add),
                onPressed: () => _addCert(_certCtrl.text),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===================== HELPERS =====================

  /// Live count of this technician's completed jobs (cheap aggregate query).
  Future<int?> _completedCount(String techId) async {
    try {
      final agg = await FirebaseFirestore.instance
          .collection('jobs')
          .where('technicianId', isEqualTo: techId)
          .where('status', isEqualTo: 'completed')
          .count()
          .get();
      return agg.count;
    } catch (_) {
      return null;
    }
  }

  Widget _sectionTitle(String text, IconData icon) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: primary),
            const SizedBox(width: 8),
            Text(text,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
          ],
        ),
      );

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.04), blurRadius: 8),
          ],
        ),
        child: child,
      );

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );

  Widget _stat(String label, String value, IconData icon, Color color) =>
      Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700)),
          Text(label,
              style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ],
      );
}

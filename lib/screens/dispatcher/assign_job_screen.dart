import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/technician_model.dart';
import '../../models/technician_vocab.dart';
import '../../services/dispatch_service.dart';
import '../../services/customer_notify.dart';

/// Admin form to create & assign a job. Picks service type + area, then the
/// Dispatch engine (dispatch_service.dart, §5) suggests the best-fit
/// technicians automatically — the admin confirms one, or picks manually.
class AssignJobScreen extends StatefulWidget {
  const AssignJobScreen({super.key});

  @override
  State<AssignJobScreen> createState() => _AssignJobScreenState();
}

class _AssignJobScreenState extends State<AssignJobScreen> {
  static const primary = Color(0xFF1E3A8A);

  final _formKey = GlobalKey<FormState>();
  final _customer = TextEditingController();
  final _phone = TextEditingController();
  final _place = TextEditingController();
  final _area = TextEditingController();

  String? _serviceKey;
  String? _technicianId;
  String _selectedTechName = '';
  String _priority = 'normal';
  bool _manualPick = false;

  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 11, minute: 0);
  bool _saving = false;

  static const _months = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
  ];

  @override
  void dispose() {
    _customer.dispose();
    _phone.dispose();
    _place.dispose();
    _area.dispose();
    super.dispose();
  }

  String _fmt(TimeOfDay t) =>
      "${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}";

  int _min(TimeOfDay t) => t.hour * 60 + t.minute;

  String get _todayStr {
    final n = DateTime.now();
    return "${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}";
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
        context: context, initialTime: isStart ? _start : _end);
    if (picked != null) {
      setState(() => isStart ? _start = picked : _end = picked);
    }
  }

  void _select(String id, String name) {
    setState(() {
      _technicianId = id;
      _selectedTechName = name;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_serviceKey == null) {
      _toast("กรุณาเลือกประเภทงาน");
      return;
    }
    if (_area.text.trim().isEmpty) {
      _toast("กรุณากรอกพื้นที่ของงาน");
      return;
    }
    if (_technicianId == null) {
      _toast("กรุณาเลือกช่างผู้รับงาน");
      return;
    }

    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final startTime =
          DateTime(now.year, now.month, now.day, _start.hour, _start.minute);
      final endTime =
          DateTime(now.year, now.month, now.day, _end.hour, _end.minute);

      await FirebaseFirestore.instance.collection('jobs').add({
        'technicianId': _technicianId,
        'customer': _customer.text.trim(),
        'phone': _phone.text.trim(),
        'service': skillLabel(_serviceKey!),
        'serviceType': _serviceKey,
        'skillKey': _serviceKey,
        'area': _area.text.trim(),
        'place': _place.text.trim(),
        'location': _place.text.trim(),
        'mapUrl': null,
        'date': _todayStr,
        'month': _months[now.month - 1],
        'start': _fmt(_start),
        'end': _fmt(_end),
        'startTime': Timestamp.fromDate(startTime),
        'endTime': Timestamp.fromDate(endTime),
        'createdAt': Timestamp.fromDate(now),
        'status': 'assigned',
        'notificationType': 'newJob',
        'priority': _priority,
        'isNotificationRead': false,
      });

      if (!mounted) return;
      // Offer to send the customer a confirmation (LINE / SMS / copy).
      final msg = CustomerNotify.messageForStatus(
        'assigned',
        customer: _customer.text.trim(),
        service: skillLabel(_serviceKey!),
        date: _todayStr,
        start: _fmt(_start),
        end: _fmt(_end),
        techName: _selectedTechName,
      );
      await showNotifyCustomerSheet(context,
          phone: _phone.text.trim(), message: msg);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _toast("บันทึกไม่สำเร็จ: $e");
      setState(() => _saving = false);
    }
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final canSuggest =
        _serviceKey != null && _area.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: const Text("มอบหมายงานใหม่"),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ===== Service type =====
            DropdownButtonFormField<String>(
              initialValue: _serviceKey,
              decoration: _dec("ประเภทงาน", Icons.build),
              items: kTechSkills.entries
                  .map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _serviceKey = v),
              validator: (v) => v == null ? "เลือกประเภทงาน" : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _customer,
              decoration: _dec("ชื่อลูกค้า", Icons.person),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? "กรอกชื่อลูกค้า" : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: _dec("เบอร์ลูกค้า (ไม่บังคับ)", Icons.phone),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _place,
              decoration: _dec("สถานที่/ที่อยู่", Icons.place),
            ),
            const SizedBox(height: 12),
            // ===== Area (drives matching) =====
            TextFormField(
              controller: _area,
              decoration: _dec("พื้นที่ (เช่น ธัญบุรี)", Icons.map),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: kAreaSuggestions
                  .map((a) => ActionChip(
                        label: Text(a, style: const TextStyle(fontSize: 12.5)),
                        onPressed: () => setState(() {
                          _area.text = a;
                        }),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _timeField("เริ่ม", _start, () => _pickTime(true))),
                const SizedBox(width: 12),
                Expanded(child: _timeField("จบ", _end, () => _pickTime(false))),
              ],
            ),
            const SizedBox(height: 12),
            // ===== Priority =====
            Row(
              children: [
                const Text("ความด่วน:", style: TextStyle(color: Colors.black54)),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text("ปกติ"),
                  selected: _priority == 'normal',
                  onSelected: (_) => setState(() => _priority = 'normal'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text("ด่วน"),
                  selectedColor: Colors.red.withValues(alpha: 0.18),
                  selected: _priority == 'urgent',
                  onSelected: (_) => setState(() => _priority = 'urgent'),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ===== Suggested technicians =====
            Row(
              children: [
                const Icon(Icons.auto_awesome, size: 18, color: primary),
                const SizedBox(width: 6),
                const Text("ช่างที่ระบบแนะนำ",
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() => _manualPick = !_manualPick),
                  child: Text(_manualPick ? "ใช้ระบบแนะนำ" : "เลือกช่างเอง"),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (_manualPick)
              _manualPicker()
            else if (!canSuggest)
              _hint("เลือก \"ประเภทงาน\" และกรอก \"พื้นที่\" ก่อน ระบบจะแนะนำช่างที่เหมาะสุดให้")
            else
              _suggestions(),

            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        _technicianId == null
                            ? "เลือกช่างก่อน"
                            : "มอบหมายงานให้ $_selectedTechName",
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===== Suggestions (nested streams: technicians + today's jobs) =====
  Widget _suggestions() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('technicians').snapshots(),
      builder: (context, techSnap) {
        if (!techSnap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final techs = techSnap.data!.docs
            .map((d) =>
                Technician.fromFirestore(d.data() as Map<String, dynamic>, d.id))
            .toList();

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('jobs')
              .where('date', isEqualTo: _todayStr)
              .snapshots(),
          builder: (context, jobSnap) {
            final dayJobs = (jobSnap.data?.docs ?? [])
                .map((d) => d.data() as Map<String, dynamic>)
                .toList();

            final criteria = DispatchCriteria(
              skillKey: _serviceKey,
              area: _area.text.trim(),
              date: _todayStr,
              startMin: _min(_start),
              endMin: _min(_end),
            );
            final matches = DispatchService.rank(
                techs: techs, c: criteria, dayJobs: dayJobs);
            final eligible = matches.where((m) => m.eligible).toList();
            final blocked = matches.where((m) => !m.eligible).toList();

            if (techs.isEmpty) {
              return _hint("ยังไม่มีช่างในระบบ");
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eligible.isEmpty)
                  _hint(
                      "ไม่มีช่างที่ผ่านเกณฑ์งานนี้\nลองปรับพื้นที่/เวลา หรือกด \"เลือกช่างเอง\"")
                else
                  ...eligible.asMap().entries.map(
                      (e) => _matchCard(e.value, best: e.key == 0)),
                if (blocked.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    title: Text("ช่างที่ไม่ผ่านเกณฑ์ (${blocked.length})",
                        style: const TextStyle(
                            fontSize: 13, color: Colors.black54)),
                    children:
                        blocked.map((m) => _blockedCard(m)).toList(),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  Widget _matchCard(TechMatch m, {bool best = false}) {
    final selected = m.tech.id == _technicianId;
    return InkWell(
      onTap: () => _select(m.tech.id, m.tech.name),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.07) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? primary : Colors.grey.withValues(alpha: 0.2),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (best)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(20)),
                    child: const Text("แนะนำสุด",
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700)),
                  ),
                Expanded(
                  child: Text(m.tech.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                _scorePill(m.score),
                if (selected) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.check_circle, color: primary, size: 22),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: m.reasons
                  .map((r) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(r,
                            style: const TextStyle(
                                fontSize: 11.5, color: Colors.black87)),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blockedCard(TechMatch m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.tech.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, color: Colors.black54)),
                const SizedBox(height: 2),
                Text(m.blockers.join(' · '),
                    style: const TextStyle(
                        fontSize: 12, color: Colors.redAccent)),
              ],
            ),
          ),
          // Let the admin override the engine and assign anyway if they must.
          TextButton(
            onPressed: () => _select(m.tech.id, m.tech.name),
            child: const Text("เลือกอยู่ดี"),
          ),
        ],
      ),
    );
  }

  Widget _scorePill(int score) {
    final color = score >= 70
        ? Colors.green
        : score >= 45
            ? Colors.orange
            : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text("$score คะแนน",
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }

  // ===== Manual picker (fallback) =====
  Widget _manualPicker() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('technicians').snapshots(),
      builder: (context, snap) {
        final items = <DropdownMenuItem<String>>[];
        final names = <String, String>{};
        if (snap.hasData) {
          for (final d in snap.data!.docs) {
            final data = d.data() as Map<String, dynamic>;
            final name = (data['name'] ?? '').toString();
            names[d.id] = name;
            items.add(DropdownMenuItem(
              value: d.id,
              child: Text("$name  (${data['phone'] ?? ''})"),
            ));
          }
        }
        return DropdownButtonFormField<String>(
          initialValue: _technicianId,
          decoration: _dec("เลือกช่างเอง", Icons.engineering),
          items: items,
          onChanged: (v) => _select(v ?? '', names[v] ?? ''),
        );
      },
    );
  }

  Widget _hint(String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text,
            style: const TextStyle(color: Colors.black54, height: 1.5)),
      );

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      );

  Widget _timeField(String label, TimeOfDay t, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: _dec(label, Icons.schedule),
        child: Text(_fmt(t), style: const TextStyle(fontSize: 16)),
      ),
    );
  }
}

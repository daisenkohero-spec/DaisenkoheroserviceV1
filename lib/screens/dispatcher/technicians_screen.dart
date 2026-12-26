import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../../models/technician_model.dart';
import '../../models/technician_vocab.dart';
import 'technician_profile_screen.dart';

/// Admin screen to manage technician home-base location + availability, which
/// powers the nearest-technician matching. No terminal needed.
///
/// Technicians self-register at `/join`; they land here as "รออนุมัติ" (pending)
/// and the admin taps "อนุมัติ" to activate them.
class TechniciansScreen extends StatelessWidget {
  const TechniciansScreen({super.key});

  static const primary = Color(0xFF1E3A8A);
  static const bg = Color(0xFFF1F5F9);

  /// Public technician self-registration link to share with new technicians.
  static const joinUrl = 'https://daisenkoheroservicev1.web.app/join';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: const Text('ช่าง & พิกัดประจำ'),
        actions: [
          IconButton(
            tooltip: 'คัดลอกลิงก์สมัครช่าง',
            icon: const Icon(Icons.link),
            onPressed: () => _copyJoinLink(context),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('technicians').snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final techs = snap.data!.docs
              .map((d) => Technician.fromFirestore(
                  d.data() as Map<String, dynamic>, d.id))
              .toList();
          // Pending (not yet approved) first, so the admin sees them on top.
          techs.sort((a, b) {
            if (a.active != b.active) return a.active ? 1 : -1;
            return a.name.compareTo(b.name);
          });
          final pendingCount = techs.where((t) => !t.active).length;

          return Column(
            children: [
              _joinLinkBar(context, pendingCount),
              Expanded(
                child: techs.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(28),
                          child: Text(
                            'ยังไม่มีช่างในระบบ\n\nกดปุ่มลิงก์ 🔗 ด้านบนเพื่อคัดลอกลิงก์สมัคร\nแล้วส่งให้ช่างสมัครเองจากมือถือได้เลย',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey, height: 1.6),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: techs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => _techTile(context, techs[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _copyJoinLink(BuildContext context) {
    Clipboard.setData(const ClipboardData(text: joinUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('คัดลอกลิงก์สมัครช่างแล้ว — ส่งให้ช่างได้เลย')),
    );
  }

  Widget _joinLinkBar(BuildContext context, int pendingCount) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pendingCount > 0)
                  Text('มีช่างรออนุมัติ $pendingCount คน',
                      style: const TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.w700,
                          fontSize: 13))
                else
                  const Text('ลิงก์ให้ช่างสมัครเอง',
                      style: TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 2),
                const Text(joinUrl,
                    style: TextStyle(color: Colors.black45, fontSize: 11.5)),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () => _copyJoinLink(context),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('คัดลอก'),
          ),
        ],
      ),
    );
  }

  Widget _techTile(BuildContext context, Technician t) {
    final pending = !t.active;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: pending
            ? Border.all(color: Colors.orange.shade300, width: 1.4)
            : null,
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(t.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                        if (pending) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20)),
                            child: const Text('รออนุมัติ',
                                style: TextStyle(
                                    color: Colors.deepOrange,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ],
                    ),
                    Text(t.phone,
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(t.hasBase ? Icons.place : Icons.location_off,
                            size: 15,
                            color: t.hasBase ? Colors.green : Colors.redAccent),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            t.hasBase
                                ? 'พิกัด: ${t.baseLat!.toStringAsFixed(4)}, ${t.baseLng!.toStringAsFixed(4)}'
                                : 'ยังไม่ตั้งพิกัดประจำ',
                            style: TextStyle(
                                fontSize: 12.5,
                                color:
                                    t.hasBase ? Colors.green : Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!pending)
                Column(
                  children: [
                    Switch(
                      value: t.active,
                      activeThumbColor: primary,
                      onChanged: (v) => _setActive(t.id, v),
                    ),
                    const Text('รับงาน', style: TextStyle(fontSize: 11)),
                  ],
                ),
              IconButton(
                icon: const Icon(Icons.edit_location_alt, color: primary),
                tooltip: 'ตั้งพิกัดประจำ',
                onPressed: () => _editBase(context, t),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _qualPreview(context, t),
          if (pending) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.check_circle, size: 18),
                label: const Text('อนุมัติ — ให้เริ่มรับงาน'),
                onPressed: () => _approve(context, t),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _openProfile(BuildContext context, Technician t) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TechnicianProfileScreen(tech: t)),
    );
  }

  /// A one-line qualification summary + tap target to open the full profile.
  Widget _qualPreview(BuildContext context, Technician t) {
    final skillText = t.skills.isEmpty
        ? 'ยังไม่ระบุทักษะ'
        : t.skills.map(skillLabel).join(', ');
    final areaText = t.serviceAreas.isEmpty
        ? 'ยังไม่ระบุพื้นที่'
        : t.serviceAreas.join(', ');
    return InkWell(
      onTap: () => _openProfile(context, t),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        t.isTrained ? Icons.school : Icons.school_outlined,
                        size: 15,
                        color: t.isTrained ? Colors.green : Colors.deepOrange,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          academyLabel(t.academyLevel),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color:
                                t.isTrained ? Colors.green : Colors.deepOrange,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text('ทักษะ: $skillText',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54)),
                  Text('พื้นที่: $areaText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: primary),
          ],
        ),
      ),
    );
  }

  void _setActive(String id, bool v) {
    FirebaseFirestore.instance
        .collection('technicians')
        .doc(id)
        .update({'active': v});
  }

  void _approve(BuildContext context, Technician t) {
    _setActive(t.id, true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('อนุมัติ ${t.name} แล้ว — เริ่มรับงานได้เลย')),
    );
  }

  void _editBase(BuildContext context, Technician t) {
    final latC =
        TextEditingController(text: t.baseLat?.toStringAsFixed(6) ?? '');
    final lngC =
        TextEditingController(text: t.baseLng?.toStringAsFixed(6) ?? '');
    bool locating = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('พิกัดประจำ · ${t.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ตั้งพิกัดฐาน/โซนประจำของช่าง ใช้คำนวณว่าใครอยู่ใกล้ลูกค้าสุด',
                style: TextStyle(fontSize: 12.5, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: latC,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
              TextField(
                controller: lngC,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: locating
                    ? null
                    : () async {
                        setD(() => locating = true);
                        try {
                          var perm = await Geolocator.checkPermission();
                          if (perm == LocationPermission.denied) {
                            perm = await Geolocator.requestPermission();
                          }
                          final pos = await Geolocator.getCurrentPosition(
                              desiredAccuracy: LocationAccuracy.high);
                          latC.text = pos.latitude.toStringAsFixed(6);
                          lngC.text = pos.longitude.toStringAsFixed(6);
                        } catch (_) {}
                        setD(() => locating = false);
                      },
                icon: const Icon(Icons.my_location, size: 18),
                label: Text(locating ? 'กำลังอ่าน...' : 'ใช้ตำแหน่งปัจจุบัน'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton(
              onPressed: () async {
                final lat = double.tryParse(latC.text.trim());
                final lng = double.tryParse(lngC.text.trim());
                if (lat == null || lng == null) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('กรอกพิกัดให้ถูกต้อง')),
                  );
                  return;
                }
                await FirebaseFirestore.instance
                    .collection('technicians')
                    .doc(t.id)
                    .update({
                  'baseLat': lat,
                  'baseLng': lng,
                  if (t.active == false) 'active': true,
                });
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );
  }
}

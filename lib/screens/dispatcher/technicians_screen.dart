import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../../models/technician_model.dart';

/// Admin screen to manage technician home-base location + availability, which
/// powers the nearest-technician matching. No terminal needed.
class TechniciansScreen extends StatelessWidget {
  const TechniciansScreen({super.key});

  static const primary = Color(0xFF1E3A8A);
  static const bg = Color(0xFFF1F5F9);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: const Text('ช่าง & พิกัดประจำ'),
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
          if (techs.isEmpty) {
            return const Center(
                child: Text('ยังไม่มีช่างในระบบ',
                    style: TextStyle(color: Colors.grey)));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: techs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _techTile(context, techs[i]),
          );
        },
      ),
    );
  }

  Widget _techTile(BuildContext context, Technician t) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
                Text(t.phone, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(t.hasBase ? Icons.place : Icons.location_off,
                        size: 15,
                        color: t.hasBase ? Colors.green : Colors.redAccent),
                    const SizedBox(width: 4),
                    Text(
                      t.hasBase
                          ? 'พิกัด: ${t.baseLat!.toStringAsFixed(4)}, ${t.baseLng!.toStringAsFixed(4)}'
                          : 'ยังไม่ตั้งพิกัดประจำ',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: t.hasBase ? Colors.green : Colors.redAccent),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            children: [
              Switch(
                value: t.active,
                activeThumbColor: primary,
                onChanged: (v) => FirebaseFirestore.instance
                    .collection('technicians')
                    .doc(t.id)
                    .update({'active': v}),
              ),
              const Text('รับงาน', style: TextStyle(fontSize: 11)),
            ],
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.edit_location_alt, color: primary),
            tooltip: 'ตั้งพิกัดประจำ',
            onPressed: () => _editBase(context, t),
          ),
        ],
      ),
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

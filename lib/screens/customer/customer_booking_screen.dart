import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../../utils/geo.dart';

/// Flip to `true` once the Google Maps JavaScript API key is configured in
/// web/index.html (and Maps SDK on Android). Until then the page captures the
/// customer's location with the browser/device GPS only (no embedded map), so
/// it works without a billing-enabled Maps key.
const bool kMapsEnabled = false;

/// Public customer booking page (no login). Reached via the `/book` route.
/// The customer pins their location and submits a request → `bookings/{id}`.
class CustomerBookingScreen extends StatefulWidget {
  const CustomerBookingScreen({super.key});

  @override
  State<CustomerBookingScreen> createState() => _CustomerBookingScreenState();
}

class _CustomerBookingScreenState extends State<CustomerBookingScreen> {
  // Air-D Solution brand palette (teal/green). This public booking page is the
  // CUSTOMER-facing Air-D brand; the dispatch + technician side stays Daisenko
  // ("บริการโดยทีมช่าง Daisenko"). Keep these in sync with css/styles.css in
  // the air-d-solution site (--accent-deep / --accent).
  static const primary = Color(0xFF227A67); // --accent-deep
  static const accent = Color(0xFF2E9E86); // --accent

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  final _address = TextEditingController();

  static const _services = [
    'ล้างแอร์',
    'ซ่อม / ไม่เย็น',
    'เติมน้ำยา',
    'ติดตั้ง',
    'ย้ายแอร์',
    'ตรวจเช็ก',
  ];
  String _service = _services.first;

  bool _urgent = false;
  bool _pdpa = false;

  double? _lat;
  double? _lng;

  bool _locating = false;
  bool _saving = false;

  bool _done = false;
  String _refNo = '';

  // --- Lightweight, free anti-spam (no App Check / Blaze needed) ---
  // When the form was first shown. A real customer needs time to pick a
  // service, pin GPS and fill fields; a bot that posts within a couple of
  // seconds of load is rejected. Threshold is deliberately tiny so it never
  // trips a genuine user.
  final DateTime _openedAt = DateTime.now();
  // Honeypot: a field kept out of sight of humans. Simple bots that fill every
  // field will populate it; if it's non-empty we silently drop the submit.
  final _hpCompany = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Keep the browser tab titled as Air-D on this public page (otherwise the
    // app's global title shows through).
    SystemChrome.setApplicationSwitcherDescription(
      const ApplicationSwitcherDescription(
        label: 'จองช่างแอร์ · Air-D Solution',
        primaryColor: 0xFF227A67,
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    _address.dispose();
    _hpCompany.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        _snack('กรุณาเปิดตำแหน่ง (Location) บนอุปกรณ์ แล้วลองใหม่');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _snack('ไม่ได้รับอนุญาตให้เข้าถึงตำแหน่ง — กรุณาอนุญาตแล้วลองใหม่');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
      _snack('บันทึกตำแหน่งแล้ว ✓');
    } catch (e) {
      _snack('อ่านตำแหน่งไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _submit() async {
    // Honeypot tripped → pretend success, write nothing. A real customer never
    // sees or fills this field.
    if (_hpCompany.text.trim().isNotEmpty) {
      setState(() {
        _done = true;
        _refNo = 'XXXXXX';
      });
      return;
    }
    // Too-fast submit (bot). A human can't pick a service, grant GPS and fill
    // the form in under ~3 seconds.
    if (DateTime.now().difference(_openedAt).inMilliseconds < 3000) {
      _snack('กรุณาตรวจทานข้อมูลอีกครั้งแล้วส่งใหม่อีกครั้ง');
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    if (_lat == null || _lng == null) {
      _snack('กรุณาปักหมุด/บันทึกตำแหน่งก่อน');
      return;
    }
    if (!_pdpa) {
      _snack('กรุณายินยอมเงื่อนไขความเป็นส่วนตัวก่อนส่งคำขอ');
      return;
    }

    setState(() => _saving = true);
    try {
      final ref = await FirebaseFirestore.instance.collection('bookings').add({
        'customer': _name.text.trim(),
        'phone': _phone.text.trim(),
        'serviceType': _service,
        'note': _note.text.trim(),
        'address': _address.text.trim(),
        'lat': _lat,
        'lng': _lng,
        'mapUrl': mapUrlFor(_lat!, _lng!),
        'priority': _urgent ? 'urgent' : 'normal',
        'pdpaConsent': true,
        'pdpaConsentAt': Timestamp.now(),
        'status': 'pending',
        'createdAt': Timestamp.now(),
      });
      if (!mounted) return;
      setState(() {
        _done = true;
        _refNo = ref.id.substring(0, 6).toUpperCase();
      });
    } catch (e) {
      _snack('ส่งคำขอไม่สำเร็จ: $e');
      setState(() => _saving = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F6F4),
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: const Text('จองช่างแอร์ · Air-D Solution'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: _done ? _confirmation() : _form(),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- form
  Widget _form() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Honeypot — kept off-screen so humans never fill it; bots often do.
          Offstage(
            offstage: true,
            child: TextField(
              controller: _hpCompany,
              autofillHints: const [AutofillHints.organizationName],
              decoration: const InputDecoration(labelText: 'Company'),
            ),
          ),
          const SizedBox(height: 4),
          const Text('แจ้งงาน / เรียกช่างถึงบ้าน',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('กรอกข้อมูลสั้น ๆ + ปักตำแหน่ง ทีมจะจัดช่างที่อยู่ใกล้คุณที่สุด',
              style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 16),

          _label('ประเภทงาน'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _services.map((s) {
              final on = s == _service;
              return ChoiceChip(
                label: Text(s),
                selected: on,
                selectedColor: primary,
                labelStyle:
                    TextStyle(color: on ? Colors.white : Colors.black87),
                onSelected: (_) => setState(() => _service = s),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          _card([
            _label('ตำแหน่งหน้างาน'),
            const SizedBox(height: 8),
            SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                ),
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.my_location),
                label: Text(_locating
                    ? 'กำลังอ่านตำแหน่ง...'
                    : 'ใช้ตำแหน่งปัจจุบันของฉัน'),
              ),
            ),
            if (_lat != null && _lng != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const Icon(Icons.place, color: Colors.green, size: 18),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'ปักหมุดแล้ว (${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)})',
                        style: const TextStyle(
                            color: Colors.green, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            if (!kMapsEnabled)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'ระบบใช้ตำแหน่ง GPS ของอุปกรณ์คุณ หากคลาดเคลื่อน โปรดระบุที่อยู่/จุดสังเกตเพิ่มด้านล่าง',
                  style: TextStyle(fontSize: 12, color: Colors.black45),
                ),
              ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _address,
              maxLines: 2,
              decoration: _dec('ที่อยู่ / จุดสังเกต', Icons.home_outlined),
            ),
          ]),
          const SizedBox(height: 12),

          _card([
            TextFormField(
              controller: _name,
              decoration: _dec('ชื่อผู้ติดต่อ', Icons.person_outline),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'กรอกชื่อ' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: _dec('เบอร์โทรติดต่อ', Icons.phone_outlined),
              validator: (v) => (v == null || v.trim().length < 8)
                  ? 'กรอกเบอร์โทรให้ถูกต้อง'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              maxLines: 3,
              decoration: _dec('อาการ / รายละเอียด (ถ้ามี)', Icons.notes),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _urgent,
              activeThumbColor: Colors.red,
              onChanged: (v) => setState(() => _urgent = v),
              title: const Text('งานด่วน (ต้องการช่างเร็วที่สุด)'),
            ),
          ]),
          const SizedBox(height: 12),

          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _pdpa,
            activeColor: primary,
            onChanged: (v) => setState(() => _pdpa = v ?? false),
            title: const Text(
              'ยินยอมให้เก็บชื่อ เบอร์ และตำแหน่ง เพื่อจัดช่างและติดต่อกลับ (PDPA)',
              style: TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 8),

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
                  : const Text('ส่งคำขอ / เรียกช่าง',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'บริการโดยทีมช่างมืออาชีพ Daisenko',
              style: TextStyle(fontSize: 12.5, color: Colors.black45),
            ),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  // --------------------------------------------------------- confirmation
  Widget _confirmation() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 72),
          const SizedBox(height: 16),
          const Text('รับคำขอแล้ว 🎉',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('เลขที่คำขอ: $_refNo',
              style: const TextStyle(fontSize: 16, color: primary)),
          const SizedBox(height: 12),
          const Text(
            'ทีม Air-D Solution กำลังจัดช่างที่อยู่ใกล้คุณที่สุด '
            'และจะติดต่อกลับทางเบอร์ที่ให้ไว้ (หรือไลน์ @airdsolution) เร็ว ๆ นี้',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, height: 1.5),
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => setState(() {
              _done = false;
              _saving = false;
              _name.clear();
              _phone.clear();
              _note.clear();
              _address.clear();
              _lat = null;
              _lng = null;
              _pdpa = false;
              _urgent = false;
            }),
            child: const Text('ส่งคำขออีกรายการ'),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- helpers
  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text(t,
            style:
                const TextStyle(fontWeight: FontWeight.w700, color: primary)),
      );

  Widget _card(List<Widget> children) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFF7FBF9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      );
}

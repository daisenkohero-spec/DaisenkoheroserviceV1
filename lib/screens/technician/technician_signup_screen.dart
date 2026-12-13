import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

/// Public technician self-registration page (route `/join`).
///
/// A technician enters name + phone + password and captures their home-base
/// location via GPS, all from their own phone. We create their Firebase Auth
/// account + a `technicians/{uid}` doc with `active: false` (pending), then
/// sign them straight back out — they can only enter the app once an admin
/// approves them in "ช่าง & พิกัด". No terminal, no Cloud Functions.
class TechnicianSignupScreen extends StatefulWidget {
  const TechnicianSignupScreen({super.key});

  @override
  State<TechnicianSignupScreen> createState() => _TechnicianSignupScreenState();
}

class _TechnicianSignupScreenState extends State<TechnicianSignupScreen> {
  static const primary = Color(0xFF1E3A8A);
  static const accent = Color(0xFF0EA5E9);

  final _formKey = GlobalKey<FormState>();
  final _nameC = TextEditingController();
  final _phoneC = TextEditingController();
  final _passC = TextEditingController();
  final _pass2C = TextEditingController();

  double? _lat;
  double? _lng;
  bool _locating = false;
  bool _consent = false;
  bool _submitting = false;
  bool _done = false;
  String? _error;

  String _emailForPhone(String phone) => '${phone.trim()}@daisenkohero.local';

  @override
  void dispose() {
    _nameC.dispose();
    _phoneC.dispose();
    _passC.dispose();
    _pass2C.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        throw Exception('denied');
      }
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('อ่านตำแหน่งไม่สำเร็จ — เปิด GPS/อนุญาตตำแหน่งแล้วลองใหม่')),
        );
      }
    }
    if (mounted) setState(() => _locating = false);
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    if (_lat == null || _lng == null) {
      setState(() => _error = 'กรุณากด"ใช้ตำแหน่งปัจจุบัน"เพื่อตั้งพิกัดประจำก่อน');
      return;
    }
    if (!_consent) {
      setState(() => _error = 'กรุณายินยอมให้เก็บข้อมูลก่อนสมัคร');
      return;
    }

    setState(() => _submitting = true);
    final phone = _phoneC.text.trim();
    try {
      // Create the Auth account (this signs the new technician in).
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailForPhone(phone),
        password: _passC.text,
      );
      final uid = cred.user!.uid;

      // Create the pending technician profile (doc id == auth uid).
      await FirebaseFirestore.instance.collection('technicians').doc(uid).set({
        'name': _nameC.text.trim(),
        'phone': phone,
        'authUid': uid,
        'baseLat': _lat,
        'baseLng': _lng,
        'active': false, // pending until an admin approves
        'status': 'pending',
        'pdpaConsent': true,
        'pdpaConsentAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Sign back out — they must wait for approval before entering the app.
      await FirebaseAuth.instance.signOut();

      if (mounted) setState(() => _done = true);
    } on FirebaseAuthException catch (e) {
      // Clean up a half-created session on failure.
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      String msg;
      if (e.code == 'email-already-in-use') {
        msg = 'เบอร์นี้ถูกใช้สมัครไปแล้ว — ถ้าลืมรหัส แจ้งแอดมินช่วยรีเซ็ตได้';
      } else if (e.code == 'weak-password') {
        msg = 'รหัสผ่านสั้นไป (อย่างน้อย 6 ตัว)';
      } else {
        msg = 'สมัครไม่สำเร็จ ลองใหม่อีกครั้ง';
      }
      if (mounted) setState(() => _error = msg);
    } catch (e) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      if (mounted) setState(() => _error = 'สมัครไม่สำเร็จ ลองใหม่อีกครั้ง');
    }
    if (mounted) setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: _done ? _successCard() : _formCard(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _formCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 14),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.engineering, color: primary, size: 44),
            const SizedBox(height: 8),
            const Text('สมัครเป็นช่าง Daisenko',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: primary)),
            const SizedBox(height: 4),
            const Text('กรอกข้อมูลจากมือถือของคุณ แล้วรอแอดมินอนุมัติ',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 18),
            TextFormField(
              controller: _nameC,
              textInputAction: TextInputAction.next,
              decoration: _dec('ชื่อ-นามสกุล', Icons.person),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'กรอกชื่อ' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneC,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: _dec('เบอร์โทร (ใช้ล็อกอิน)', Icons.phone),
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.length < 9) return 'กรอกเบอร์โทรให้ถูกต้อง';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passC,
              obscureText: true,
              textInputAction: TextInputAction.next,
              decoration: _dec('ตั้งรหัสผ่าน (อย่างน้อย 6 ตัว)', Icons.lock),
              validator: (v) =>
                  (v == null || v.length < 6) ? 'รหัสผ่านอย่างน้อย 6 ตัว' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pass2C,
              obscureText: true,
              decoration: _dec('ยืนยันรหัสผ่าน', Icons.lock_outline),
              validator: (v) =>
                  (v != _passC.text) ? 'รหัสผ่านไม่ตรงกัน' : null,
            ),
            const SizedBox(height: 16),
            _locationBox(),
            const SizedBox(height: 14),
            InkWell(
              onTap: () => setState(() => _consent = !_consent),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _consent,
                    activeColor: primary,
                    onChanged: (v) => setState(() => _consent = v ?? false),
                  ),
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'ยินยอมให้ Daisenko เก็บชื่อ เบอร์ และพิกัดประจำ เพื่อใช้จัดงานให้ช่าง',
                        style: TextStyle(fontSize: 12.5, color: Colors.black54),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
              ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Text('สมัคร',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _locationBox() {
    final has = _lat != null && _lng != null;
    return Container(
      decoration: BoxDecoration(
        color: has ? const Color(0xFFE8F5E9) : const Color(0xFFF7FBFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: has ? Colors.green.shade300 : accent.withValues(alpha: 0.4)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(has ? Icons.check_circle : Icons.place,
                  size: 18, color: has ? Colors.green : accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  has
                      ? 'ตั้งพิกัดประจำแล้ว (${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)})'
                      : 'พิกัดประจำ — จุดที่คุณเริ่มงานบ่อย (บ้าน/ร้าน)',
                  style: TextStyle(
                      fontSize: 12.5,
                      color: has ? Colors.green.shade800 : Colors.black54),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _locating ? null : _useCurrentLocation,
            icon: _locating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location, size: 18),
            label: Text(_locating
                ? 'กำลังอ่านตำแหน่ง...'
                : (has ? 'อ่านตำแหน่งใหม่' : 'ใช้ตำแหน่งปัจจุบัน')),
          ),
        ],
      ),
    );
  }

  Widget _successCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 14),
        ],
      ),
      padding: const EdgeInsets.all(26),
      child: Column(
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 56),
          const SizedBox(height: 12),
          const Text('สมัครเรียบร้อย!',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w800, color: primary)),
          const SizedBox(height: 10),
          const Text(
            'รอแอดมินกด "อนุมัติ" สักครู่\nจากนั้นเข้าแอปแล้วล็อกอินด้วย:',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, height: 1.5),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• เบอร์โทร: ${_phoneC.text.trim()}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const Text('• รหัสผ่าน: ที่ตั้งไว้ตอนสมัคร',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () {
              setState(() {
                _done = false;
                _nameC.clear();
                _phoneC.clear();
                _passC.clear();
                _pass2C.clear();
                _lat = null;
                _lng = null;
                _consent = false;
                _error = null;
              });
            },
            child: const Text('สมัครช่างอีกคน'),
          ),
        ],
      ),
    );
  }

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: primary),
        filled: true,
        fillColor: const Color(0xFFF7FBFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
      );
}

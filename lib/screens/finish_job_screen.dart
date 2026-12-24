import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../providers/job_provider.dart';
import '../services/activity_service.dart';
import '../models/job_model.dart';
import '../utils/review_request.dart';
import 'nav_screen.dart';

class FinishJobScreen extends StatefulWidget {
  final Job job;
  const FinishJobScreen({super.key, required this.job});

  @override
  State<FinishJobScreen> createState() => _FinishJobScreenState();
}

class _FinishJobScreenState extends State<FinishJobScreen> {
  bool _isSubmitting = false;
  final ImagePicker _picker = ImagePicker();
  XFile? _image;

  String _formatDuration(int minutes) {
    final hours = minutes ~/ 60;
    final mins = minutes % 60;

    if (hours > 0 && mins > 0) {
      return "$hours ชั่วโมง $mins นาที";
    } else if (hours > 0) {
      return "$hours ชั่วโมง";
    } else {
      return "$mins นาที";
    }
  }

  /// ===== DESIGN SYSTEM  =====
  static const primaryColor = Color(0xFF1E3A8A); // Indigo 800
  static const accentColor = Color(0xFF1E40AF); // Indigo 700
  static const bgColor = Color(0xFFF1F5F9);
  static const cardRadius = 24.0;

  /// ================= IMAGE =================
  Future<void> _pickImage() async {
    final img = await _picker.pickImage(source: ImageSource.gallery);

    if (img == null) return;

    setState(() {
      _image = img;
    });
  }

  /// ================= UPLOAD =================
  /// อัปโหลดรูปด้วย bytes (รองรับทั้ง web และ mobile) แล้วคืน download URL
  Future<String> _uploadPhoto(XFile image) async {
    final bytes = await image.readAsBytes();

    final rawExt = image.name.contains('.')
        ? image.name.split('.').last.toLowerCase()
        : 'jpg';
    final contentType = (rawExt == 'jpg' || rawExt == 'jpeg')
        ? 'image/jpeg'
        : 'image/$rawExt';

    final ref = FirebaseStorage.instance.ref(
      'job_photos/${widget.job.id}/${DateTime.now().millisecondsSinceEpoch}.$rawExt',
    );

    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }

  /// ================= SUBMIT =================
  Future<void> _submitFinishJob() async {
    if (_image == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("กรุณาถ่ายรูปก่อนยืนยันจบงาน")),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final jobProvider = context.read<JobProvider>();

    widget.job.startedWorkingAt ??= DateTime.now();

    widget.job.finishedAt = DateTime.now();
    widget.job.status = JobStatus.completed;

    // อัปโหลดรูปขึ้น Firebase Storage แล้วเก็บ URL (ไม่ใช่ path ในเครื่อง)
    String? photoUrl;
    try {
      photoUrl = await _uploadPhoto(_image!);
      widget.job.imagePath = photoUrl;
    } catch (e) {
      // อัปโหลดไม่สำเร็จ: ยังจบงานได้ แต่เก็บ path ในเครื่องไว้ชั่วคราว
      widget.job.imagePath = _image!.path;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("อัปโหลดรูปไม่สำเร็จ บันทึกงานแบบไม่มีรูป: $e")),
        );
      }
    }

    await jobProvider.updateJob(widget.job);

    // บันทึกเหตุการณ์จบงาน (พร้อมรูป) ลง activity_events
    final start = widget.job.startedWorkingAt;
    await ActivityService.log(
      type: ActivityService.jobFinish,
      technicianId: widget.job.technicianId,
      jobId: widget.job.id,
      meta: {
        "service": widget.job.service,
        "hasPhoto": photoUrl != null,
        if (photoUrl != null) "photoUrl": photoUrl,
        if (start != null)
          "durationMin":
              widget.job.finishedAt!.difference(start).inMinutes.abs(),
      },
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    // ✅ จบงานแล้ว → ชวนช่างส่งลิงก์ขอรีวิว Google ให้ลูกค้าทันที
    // (จังหวะที่ลูกค้าพอใจที่สุด = ได้รีวิวง่ายสุด)
    await _showReviewSheet();

    if (!mounted) return;
    //  รีเฟรชหน้าเดิมแทน push ใหม่
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const NavScreen(initialIndex: 2)),
      (route) => false,
    );
  }

  /// ================= REVIEW REQUEST =================
  Future<void> _showReviewSheet() async {
    final message = buildReviewMessage(widget.job.customer);
    final hasPhone = widget.job.phone.trim().isNotEmpty;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          24 + MediaQuery.of(ctx).viewPadding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 5,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 48),
            const SizedBox(height: 10),
            const Text(
              "ขอรีวิวจากลูกค้า",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "งานเสร็จแล้ว! ส่งลิงก์ให้ลูกค้าให้ดาว ⭐ Google "
              "ช่วยให้ทีมมีงานเข้ามากขึ้น",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600], height: 1.4),
            ),
            const SizedBox(height: 22),

            /// ส่ง SMS ให้เบอร์ลูกค้า (ปุ่มหลัก)
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (hasPhone) {
                    final ok = await launchReviewSms(widget.job.phone, message);
                    if (!ok) await copyReviewMessage(message);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok
                              ? "เปิดข้อความถึงลูกค้าแล้ว กดส่งได้เลย"
                              : "เปิดแอปข้อความไม่ได้ — คัดลอกข้อความไว้ให้แล้ว"),
                        ),
                      );
                    }
                  } else {
                    await copyReviewMessage(message);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text("ไม่มีเบอร์ลูกค้า — คัดลอกข้อความไว้ให้แล้ว วางใน LINE ได้เลย"),
                        ),
                      );
                    }
                  }
                },
                icon: Icon(hasPhone ? Icons.sms_rounded : Icons.copy_rounded),
                label: Text(
                  hasPhone ? "ส่ง SMS ขอรีวิวให้ลูกค้า" : "คัดลอกข้อความขอรีวิว",
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            /// เปิดหน้ารีวิวให้ลูกค้ากดหน้างาน
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryColor,
                  side: const BorderSide(color: primaryColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await launchReviewPage();
                },
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text(
                  "เปิดหน้ารีวิวให้ลูกค้ากดหน้างาน",
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 6),

            /// ข้าม
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                "ข้ามไปก่อน",
                style: TextStyle(color: Colors.grey[500]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ================= TIME =================
  DateTime? _parseStartTime() {
    if (widget.job.start == null) return null;

    try {
      final parts = widget.job.start!.split(':');
      final now = DateTime.now();

      return DateTime(
        now.year,
        now.month,
        now.day,
        int.parse(parts[0]),
        int.parse(parts[1]),
      );
    } catch (_) {
      return null;
    }
  }

  String _formatTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final startTime = widget.job.startedWorkingAt;
    final endTime = DateTime.now();

    final durationMin = startTime == null
        ? null
        : endTime.difference(startTime).inMinutes.abs();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(110),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 50, 16, 20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [const Color(0xFF1E3A8A), const Color(0xFF1E40AF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(28),
              bottomRight: Radius.circular(28),
            ),
            boxShadow: [
              BoxShadow(
                color: accentColor.withOpacity(.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.arrow_back, color: Colors.white),
                ),
              ),
              const Spacer(),
              const Text(
                "จบงาน",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              const SizedBox(width: 40),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          /// ===== CONTENT (SCROLL ได้) =====
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  /// SUCCESS STATUS
                  Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(.08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle, color: accentColor, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          "งานเสร็จสิ้นแล้ว",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: accentColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Text(
                    "รายละเอียดงาน",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 12),

                  /// INFO CARD
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.job.customer,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: primaryColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.job.service,
                          style: const TextStyle(color: Colors.grey),
                        ),
                        const SizedBox(height: 20),
                        const Divider(),
                        const SizedBox(height: 20),

                        _row("เริ่มงาน", widget.job.start ?? "--:--"),
                        const SizedBox(height: 12),
                        _row("จบงาน", _formatTime(endTime)),

                        if (durationMin != null) ...[
                          const SizedBox(height: 20),
                          const Divider(),
                          const SizedBox(height: 16),

                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: accentColor.withOpacity(.06),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  "เวลาที่ใช้",
                                  style: TextStyle(color: Colors.grey),
                                ),
                                Text(
                                  _formatDuration(durationMin),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: accentColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  /// PHOTO CARD
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "รูปงานที่สำเร็จ",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: primaryColor,
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (_image == null)
                          OutlinedButton.icon(
                            onPressed: _pickImage,
                            icon: const Icon(Icons.camera_alt),
                            label: const Text("ถ่ายรูปงาน"),
                          )
                        else
                          Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.file(
                                  File(_image!.path),
                                  height: 180,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: _pickImage,
                                child: const Text("ถ่ายใหม่"),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),

          /// ===== FIXED BUTTON =====
          Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            color: bgColor,
            child: SizedBox(
              height: 56,
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: _isSubmitting ? null : _submitFinishJob,
                child: _isSubmitting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        "ยืนยันจบงาน",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ===== UI HELPERS =====
  Widget _card(Widget child) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.04),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _row(String label, String value, {bool highlight = false}) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: highlight ? accentColor : primaryColor,
          ),
        ),
      ],
    );
  }
}

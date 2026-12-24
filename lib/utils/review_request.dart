import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// ======================================================================
/// ขอรีวิว Google จากลูกค้าหลังจบงาน
///
/// รีวิว Google = ตัวดันอันดับ "ช่างแอร์ใกล้ฉัน" บนแผนที่ (Map Pack)
/// และเพิ่มความน่าเชื่อถือให้หน้าจอง → ช่างกดส่งลิงก์ให้ลูกค้าตอนจบงาน
/// ซึ่งเป็นจังหวะที่ลูกค้าพอใจที่สุด
/// ======================================================================

/// ลิงก์เขียนรีวิว Google ของ Air-D Solution by สมบัติวิศวกรรม
/// (ได้มาจาก GBP → "ขอให้รีวิว")
const String kGoogleReviewUrl = 'https://g.page/r/CTmv4m_qTyinEBM/review';

/// ข้อความขอรีวิวที่จะส่งให้ลูกค้า (ปรับชื่อลูกค้าให้อัตโนมัติ)
String buildReviewMessage(String? customerName) {
  final name = (customerName ?? '').trim();
  final hello = name.isEmpty ? 'สวัสดีครับ' : 'สวัสดีครับคุณ$name';
  return '$hello 🙏\n'
      'ขอบคุณที่ใช้บริการ Air-D Solution ครับ\n'
      'ถ้าพอใจในบริการ รบกวนให้ ⭐ รีวิวสั้นๆ ให้ทีมช่างหน่อยนะครับ '
      '(ใช้เวลาแค่ 10 วินาที)\n'
      '$kGoogleReviewUrl';
}

/// ทำให้เบอร์โทรเป็นรูปแบบที่ลิงก์ sms: ใช้ได้ (เอาช่องว่าง/ขีดออก)
String _normalizePhone(String phone) =>
    phone.replaceAll(RegExp(r'[\s\-()]'), '').trim();

/// เปิดแอปข้อความ (SMS) พร้อมข้อความ + ลิงก์รีวิว ส่งถึงเบอร์ลูกค้า
/// คืน true ถ้าเปิดแอปสำเร็จ
Future<bool> launchReviewSms(String phone, String message) async {
  final to = _normalizePhone(phone);
  if (to.isEmpty) return false;
  // ใช้ query 'body' — รองรับทั้ง Android และ iOS
  final uri = Uri(
    scheme: 'sms',
    path: to,
    queryParameters: {'body': message},
  );
  if (await canLaunchUrl(uri)) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  return false;
}

/// เปิดหน้ารีวิว Google โดยตรง (เผื่อช่างเปิดให้ลูกค้าดูหน้างาน)
Future<bool> launchReviewPage() async {
  final uri = Uri.parse(kGoogleReviewUrl);
  if (await canLaunchUrl(uri)) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  return false;
}

/// คัดลอกข้อความ+ลิงก์รีวิวไปคลิปบอร์ด (เผื่อส่งทาง LINE เอง)
Future<void> copyReviewMessage(String message) async {
  await Clipboard.setData(ClipboardData(text: message));
}

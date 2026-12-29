import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// One-tap customer notifications for the dispatcher.
///
/// Builds a ready-to-send Thai status message for a job and lets the admin
/// send it through LINE (opens LINE with the text pre-filled; the admin picks
/// the customer's chat) or SMS, or copy it. This needs no backend, no Blaze
/// plan and no stored LINE userId — it works today, including on mobile.
///
/// The fully-automatic path (a Cloud Function pushing to the customer's LINE
/// when status changes) additionally needs: Blaze plan + the LINE Messaging
/// API channel token + the customer's LINE userId (captured via a LINE booking
/// / login flow). See FSM_PLATFORM_DESIGN.md §2.
class CustomerNotify {
  static const brand = 'Daisenko Hero Service';

  /// Pick the right message for the job's current status.
  static String messageForStatus(
    String status, {
    required String customer,
    required String service,
    required String date,
    required String start,
    required String end,
    required String techName,
  }) {
    final who = customer.trim().isEmpty ? 'ลูกค้า' : customer.trim();
    final tech = techName.trim();
    switch (status) {
      case 'traveling':
        return 'สวัสดีครับคุณ$who 🚗\n\n'
            'ช่าง${tech.isEmpty ? '' : ' $tech'} กำลังเดินทางไปหาคุณแล้ว '
            'สำหรับงาน "$service" ครับ\nรบกวนเตรียมพร้อมรับบริการนะครับ 🙏\n\n— $brand';
      case 'working':
      case 'accepted':
        return 'สวัสดีครับคุณ$who 🔧\n\n'
            'ช่าง${tech.isEmpty ? '' : ' $tech'} ถึงหน้างานและเริ่มให้บริการ '
            '"$service" แล้วครับ\n\n— $brand';
      case 'completed':
        return 'สวัสดีครับคุณ$who ✅\n\n'
            'งาน "$service" เสร็จเรียบร้อยแล้วครับ ขอบคุณที่ใช้บริการ $brand 🙏\n'
            'หากมีข้อสงสัยหรือพบปัญหาหลังบริการ ติดต่อเราได้เลยครับ';
      case 'assigned':
      default:
        return 'สวัสดีครับคุณ$who 🙏\n\n'
            'ยืนยันการจองบริการกับ $brand\n'
            '• บริการ: $service\n'
            '• วันที่: $date\n'
            '• เวลา: $start-$end\n'
            '${tech.isEmpty ? '' : '• ช่าง: $tech\n'}'
            '\nทีมงานจะติดต่อก่อนเข้าให้บริการครับ ขอบคุณที่ไว้วางใจครับ';
    }
  }

  /// Opens LINE with [text] pre-filled; the admin chooses the customer chat.
  static Future<bool> sendViaLine(String text) async {
    final uri =
        Uri.parse('https://line.me/R/msg/text/?${Uri.encodeComponent(text)}');
    return _launch(uri);
  }

  /// Opens the SMS composer to [phone] with [text] pre-filled.
  static Future<bool> sendViaSms(String phone, String text) async {
    final uri = Uri.parse('sms:$phone?body=${Uri.encodeComponent(text)}');
    return _launch(uri);
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

/// Bottom sheet: preview the message, then copy / send via LINE / send via SMS.
Future<void> showNotifyCustomerSheet(
  BuildContext context, {
  required String phone,
  required String message,
}) {
  const primary = Color(0xFF1E3A8A);
  const line = Color(0xFF06C755);
  final hasPhone = phone.trim().isNotEmpty;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      Future<void> toast(String m) async {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(m)));
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.campaign, color: primary),
                SizedBox(width: 8),
                Text('แจ้งลูกค้า',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(message,
                  style: const TextStyle(fontSize: 13.5, height: 1.5)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      foregroundColor: primary,
                    ),
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('คัดลอก'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: message));
                      await toast('คัดลอกข้อความแล้ว');
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: line,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.chat, size: 18),
                    label: const Text('ส่งทาง LINE'),
                    onPressed: () async {
                      final ok = await CustomerNotify.sendViaLine(message);
                      if (!ok) await toast('เปิด LINE ไม่ได้ — ลองคัดลอกแทน');
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                icon: const Icon(Icons.sms_outlined, size: 18),
                label: Text(hasPhone
                    ? 'ส่ง SMS ไปที่ $phone'
                    : 'ไม่มีเบอร์ลูกค้า (ส่ง SMS ไม่ได้)'),
                onPressed: hasPhone
                    ? () async {
                        final ok =
                            await CustomerNotify.sendViaSms(phone, message);
                        if (!ok) await toast('เปิด SMS ไม่ได้');
                      }
                    : null,
              ),
            ),
          ],
        ),
      );
    },
  );
}

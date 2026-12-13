// Cloud Functions — Daisenko Hero Service
//
// notifyNewBooking: when a customer submits a booking on the public /book page
// (a new doc in `bookings`), push an instant FCM alert to every signed-in
// admin/dispatcher device (tokens stored in `dispatch_tokens`). This is what
// makes the "ลูกค้าจอง → ทีมรู้ทันที → จัดช่างภายใน 1 ชม." promise real.
//
// Region asia-southeast1 (Singapore) — closest to Thailand for low latency.

import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { logger } from "firebase-functions";
import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";

initializeApp();
const db = getFirestore();

export const notifyNewBooking = onDocumentCreated(
  {
    document: "bookings/{bookingId}",
    region: "asia-southeast1",
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const b = snap.data() || {};

    // Only alert on genuinely new, pending requests.
    if (b.status && b.status !== "pending") return;

    // Collect all dispatcher device tokens.
    const tokensSnap = await db.collection("dispatch_tokens").get();
    const tokenDocs = tokensSnap.docs
      .map((d) => ({ id: d.id, token: d.data().fcmToken }))
      .filter((t) => typeof t.token === "string" && t.token.length > 0);

    if (tokenDocs.length === 0) {
      logger.warn("New booking but no dispatch_tokens registered", {
        bookingId: event.params.bookingId,
      });
      return;
    }

    const service = (b.serviceType || "งานแอร์").toString();
    const customer = (b.customer || "ลูกค้า").toString();
    const area = (b.address || "").toString();
    const phone = (b.phone || "").toString();
    const urgent = b.priority === "urgent";

    const title = `${urgent ? "🚨 งานด่วน! " : "📍 มีงานใหม่! "}${service}`;
    const bodyParts = [customer];
    if (phone) bodyParts.push(phone);
    if (area) bodyParts.push(area.length > 60 ? area.slice(0, 60) + "…" : area);
    const body = bodyParts.join(" · ");

    const message = {
      notification: { title, body },
      data: {
        type: "new_booking",
        bookingId: event.params.bookingId,
        priority: urgent ? "urgent" : "normal",
      },
      android: {
        priority: "high",
        notification: {
          sound: "default",
          channelId: "new_bookings",
        },
      },
      apns: {
        payload: { aps: { sound: "default" } },
      },
      webpush: {
        notification: { title, body, icon: "/icons/Icon-192.png" },
      },
    };

    const tokens = tokenDocs.map((t) => t.token);
    const res = await getMessaging().sendEachForMulticast({ ...message, tokens });

    logger.info("Booking alert sent", {
      bookingId: event.params.bookingId,
      sent: res.successCount,
      failed: res.failureCount,
    });

    // Clean up tokens that are no longer valid (uninstalled / expired).
    const stale = [];
    res.responses.forEach((r, i) => {
      if (!r.success) {
        const code = r.error?.code || "";
        if (
          code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token" ||
          code === "messaging/invalid-argument"
        ) {
          stale.push(tokenDocs[i].id);
        }
      }
    });
    if (stale.length) {
      await Promise.all(
        stale.map((id) =>
          db.collection("dispatch_tokens").doc(id).delete().catch(() => {})
        )
      );
      logger.info("Removed stale dispatch tokens", { count: stale.length });
    }
  }
);

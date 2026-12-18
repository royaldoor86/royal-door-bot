import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();

// عدّادات إحصائيات الغرفة — تُزاد تلقائياً عند كل حدث حقيقي
// (العميل لا يستطيع تعديل حقول الغرفة مباشرة حسب قواعد Firestore)

export const trackRoomVisitor = functions
  .region("us-central1")
  .firestore.document("rooms/{roomId}/online_users/{uid}")
  .onCreate(async (_snap, context) => {
    await db.collection("rooms").doc(context.params.roomId).update({
      totalVisitors: admin.firestore.FieldValue.increment(1),
    });
  });

export const trackRoomGift = functions
  .region("us-central1")
  .firestore.document("rooms/{roomId}/gift_events/{eventId}")
  .onCreate(async (_snap, context) => {
    await db.collection("rooms").doc(context.params.roomId).update({
      totalGifts: admin.firestore.FieldValue.increment(1),
    });
  });

export const trackRoomBattle = functions
  .region("us-central1")
  .firestore.document("battle_history/{docId}")
  .onCreate(async (snap, _context) => {
    const roomId = snap.data()?.roomId;
    if (!roomId) return;
    await db.collection("rooms").doc(roomId).update({
      totalBattles: admin.firestore.FieldValue.increment(1),
    });
  });

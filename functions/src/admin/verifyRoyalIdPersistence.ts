import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();

/**
 * دالة التحقق من استمرارية الرقم المميز
 * يمكن استدعاؤها من التطبيق أو عبر REST API
 */
export const verifyRoyalIdPersistence = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  }

  const uid = context.auth.uid;
  const targetUserId = data?.targetUserId || uid;

  const userDoc = await db.collection('users').doc(targetUserId).get();
  
  if (!userDoc.exists) {
    return {
      success: false,
      error: 'المستخدم غير موجود',
      userId: targetUserId,
      royalId: 'N/A',
      issue: 'المستخدم غير موجود',
      recommendation: 'تحقق من UID المستخدم'
    };
  }

  const userData = userDoc.data() as Record<string, any>;
  const royalId = userData['royalId']?.toString() || 'N/A';
  const assignmentSource = userData['royalIdAssignmentSource']?.toString() || null;
  const assignedAt = userData['royalIdAssignedAt'];
  const shortId = userData['shortId']?.toString();

  let issue: string | null = null;
  let recommendation = '';

  // التحقق من أن المستخدم لديه رقم مميز
  if (!royalId || royalId === 'N/A') {
    issue = 'المستخدم لا يملك رقم مميز';
    recommendation = 'يجب أن يكون لدى كل مستخدم رقم مميز';
  }

  // التحقق من أن الرقم من special_ids
  const isSpecialId = assignmentSource?.startsWith('special_ids/') || false;

  if (isSpecialId) {
    // التحقق من أن الرقم لا يزال محجوزاً في special_ids
    const docId = assignmentSource!.split('/')[1];
    const specialDoc = await db.collection('special_ids').doc(docId).get();
    
    if (specialDoc.exists) {
      const specialData = specialDoc.data() as Record<string, any>;
      const isSold = specialData['isSold'] === true;
      const ownerUid = specialData['ownerUid']?.toString();

      if (!isSold) {
        issue = 'الرقم المميز محجوز في special_ids لكن isSold = false';
        recommendation = 'يجب أن يكون isSold = true للرقم المباع';
      }

      if (ownerUid !== targetUserId) {
        issue = 'الرقم المميز محجوز لمستخدم آخر';
        recommendation = `ownerUid في special_ids هو ${ownerUid} بينما المستخدم الحالي هو ${targetUserId}`;
      }
    } else {
      issue = 'مستند special_ids غير موجود';
      recommendation = 'تم حذف مستند الرقم المميز من المتجر';
    }
  }

  // التحقق من التزامن بين royalId و shortId
  if (royalId !== shortId) {
    issue = 'عدم تطابق بين royalId و shortId';
    recommendation = `royalId: ${royalId}, shortId: ${shortId}`;
  }

  return {
    success: true,
    userId: targetUserId,
    royalId,
    assignmentSource,
    assignedAt: assignedAt?.toDate()?.toISOString() || null,
    isSpecialId,
    issue,
    recommendation,
    status: issue ? 'error' : 'ok'
  };
});

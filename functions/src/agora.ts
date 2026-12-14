import * as functions from "firebase-functions";
import {RtcTokenBuilder, RtcRole} from "agora-token";

export const generateAgoraToken = functions
  .https.onCall(async (data, context) => {
  // التحقق من تسجيل الدخول
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "يجب تسجيل الدخول لتوليد التوكن"
    );
  }

  const appId = "2042a5996de7444e9a72babc8527b25e";
  const appCertificate = process.env.AGORA_APP_CERTIFICATE || "";
  if (!appCertificate) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "إعداد Agora السري غير متوفر"
    );
  }

  const channelName = data.channelName;
  if (!channelName) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "اسم القناة مطلوب"
    );
  }

  const uid = 0; // استخدام 0 يعني أن أغورا ستخصص UID تلقائياً
  const role = RtcRole.PUBLISHER;
  const expirationTimeInSeconds = 3600; // ساعة واحدة
  const currentTimestamp = Math.floor(Date.now() / 1000);
  const privilegeExpiredTimestamp = currentTimestamp + expirationTimeInSeconds;

  const token = RtcTokenBuilder.buildTokenWithUid(
    appId,
    appCertificate,
    channelName,
    uid,
    role,
    privilegeExpiredTimestamp,
    privilegeExpiredTimestamp
  );

  return {
    token: token,
  };
  });

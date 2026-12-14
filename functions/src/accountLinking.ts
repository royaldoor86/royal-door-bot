import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';

admin.initializeApp();
const db = admin.firestore();

/**
 * Cloud Function للتحقق من الحسابات الموحدة وربطها
 * يبحث عن حسابات موجودة بنفس البريد الإلكتروني أو رقم الهاتف
 * ويربطها بحساب موحد
 */
export const checkAndLinkAccounts = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'يجب تسجيل الدخول'
    );
  }

  const { email, phoneNumber, providerId, providerType } = data;
  const currentUid = context.auth.uid;

  try {
    console.log('🔍 البحث عن حساب موحد');
    console.log('📧 Email:', email);
    console.log('📱 Phone:', phoneNumber);
    console.log('🆔 Provider ID:', providerId);
    console.log('🔧 Provider Type:', providerType);

    // التحقق من صحة البيانات
    if (!email && !phoneNumber && !providerId) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'يجب توفير بريد إلكتروني أو رقم هاتف أو معرف مزود'
      );
    }

    // البحث عن حساب موحد
    let existingAccountId: string | null = null;

    // البحث بالبريد الإلكتروني
    if (email) {
      const emailQuery = await db.collection('users')
        .where('email', '==', email.toLowerCase().trim())
        .limit(1)
        .get();

      if (!emailQuery.empty) {
        existingAccountId = emailQuery.docs[0].id;
        console.log('✅ تم العثور على حساب بالبريد الإلكتروني:', existingAccountId);
      }

      // البحث في مجموعة ربط الحسابات
      if (!existingAccountId) {
        const linkingQuery = await db.collection('account_linking')
          .where('email', '==', email.toLowerCase().trim())
          .limit(1)
          .get();

        if (!linkingQuery.empty) {
          existingAccountId = linkingQuery.docs[0].data().primaryUid;
          console.log('✅ تم العثور على حساب موحد بالبريد الإلكتروني:', existingAccountId);
        }
      }
    }

    // البحث برقم الهاتف
    if (!existingAccountId && phoneNumber) {
      const normalizedPhone = phoneNumber.replace(/[\s\-\(\)]/g, '');
      const phoneQuery = await db.collection('users')
        .where('phoneNumber', '==', normalizedPhone)
        .limit(1)
        .get();

      if (!phoneQuery.empty) {
        existingAccountId = phoneQuery.docs[0].id;
        console.log('✅ تم العثور على حساب برقم الهاتف:', existingAccountId);
      }

      // البحث في مجموعة ربط الحسابات
      if (!existingAccountId) {
        const linkingQuery = await db.collection('account_linking')
          .where('phoneNumber', '==', normalizedPhone)
          .limit(1)
          .get();

        if (!linkingQuery.empty) {
          existingAccountId = linkingQuery.docs[0].data().primaryUid;
          console.log('✅ تم العثور على حساب موحد برقم الهاتف:', existingAccountId);
        }
      }
    }

    // البحث بمعرف المزود الاجتماعي
    if (!existingAccountId && providerId) {
      const providerQuery = await db.collection('account_linking')
        .where('providerIds', 'array-contains', providerId)
        .limit(1)
        .get();

      if (!providerQuery.empty) {
        existingAccountId = providerQuery.docs[0].data().primaryUid;
        console.log('✅ تم العثور على حساب بمعرف المزود:', existingAccountId);
      }
    }

    // معالجة النتيجة
    if (existingAccountId && existingAccountId !== currentUid) {
      // وجدنا حساباً موحداً مختلفاً
      console.log('🔗 ربط المستخدم الحالي بالحساب الموحد:', existingAccountId);

      // تحديث المستخدم الحالي
      await db.collection('users').doc(currentUid).update({
        primaryAccountId: existingAccountId,
        isPrimaryAccount: false,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      // ربط طريقة المصادقة بالحساب الأساسي
      await linkAuthProvider(existingAccountId, providerType, email, phoneNumber, providerId);

      return {
        success: true,
        linked: true,
        primaryAccountId: existingAccountId,
        message: 'تم ربط الحساب بنجاح',
      };
    } else if (existingAccountId === currentUid) {
      // المستخدم هو بالفعل الحساب الأساسي
      console.log('✅ المستخدم هو الحساب الأساسي بالفعل');

      // تحديث ربط طريقة المصادقة
      await linkAuthProvider(currentUid, providerType, email, phoneNumber, providerId);

      return {
        success: true,
        linked: false,
        primaryAccountId: currentUid,
        message: 'الحساب هو الحساب الأساسي بالفعل',
      };
    } else {
      // لا يوجد حساب موحد، إنشاء ربط جديد
      console.log('✅ لا يوجد حساب موحد، إنشاء ربط جديد');

      await linkAuthProvider(currentUid, providerType, email, phoneNumber, providerId);

      return {
        success: true,
        linked: false,
        primaryAccountId: currentUid,
        message: 'تم إنشاء ربط جديد',
      };
    }
  } catch (error) {
    console.error('❌ خطأ في التحقق من الحسابات الموحدة:', error);
    throw new functions.https.HttpsError(
      'internal',
      'حدث خطأ أثناء التحقق من الحسابات الموحدة'
    );
  }
});

/**
 * دالة مساعدة لربط طريقة المصادقة
 */
async function linkAuthProvider(
  primaryUid: string,
  providerType: string,
  email?: string,
  phoneNumber?: string,
  providerId?: string
): Promise<void> {
  const linkingRef = db.collection('account_linking').doc(primaryUid);
  const doc = await linkingRef.get();

  const linkingData: any = {
    primaryUid,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  if (doc.exists) {
    const existingData = doc.data()!;
    
    // تحديث قائمة المزودين
    const providers = existingData.providers || [];
    if (!providers.includes(providerType)) {
      providers.push(providerType);
      linkingData.providers = providers;
    }

    // تحديث قائمة معرفات المزودين
    if (providerId) {
      const providerIds = existingData.providerIds || [];
      if (!providerIds.includes(providerId)) {
        providerIds.push(providerId);
        linkingData.providerIds = providerIds;
      }
    }

    // تحديث البريد الإلكتروني إذا لم يكن موجوداً
    if (email && (!existingData.email || existingData.email === '')) {
      linkingData.email = email.toLowerCase().trim();
    }

    // تحديث رقم الهاتف إذا لم يكن موجوداً
    if (phoneNumber && (!existingData.phoneNumber || existingData.phoneNumber === '')) {
      linkingData.phoneNumber = phoneNumber.replace(/[\s\-\(\)]/g, '');
    }

    await linkingRef.update(linkingData);
  } else {
    // إنشاء سجل ربط جديد
    linkingData.providers = [providerType];
    linkingData.providerIds = providerId ? [providerId] : [];
    linkingData.email = email ? email.toLowerCase().trim() : '';
    linkingData.phoneNumber = phoneNumber ? phoneNumber.replace(/[\s\-\(\)]/g, '') : '';
    linkingData.providerDetails = {};
    linkingData.createdAt = admin.firestore.FieldValue.serverTimestamp();

    await linkingRef.set(linkingData);
  }

  // تحديث بيانات المستخدم الأساسية
  const userRef = db.collection('users').doc(primaryUid);
  const userDoc = await userRef.get();

  if (userDoc.exists) {
    const userData = userDoc.data()!;
    const updates: any = {};

    const providers = userData.authProviders || [];
    if (!providers.includes(providerType)) {
      providers.push(providerType);
      updates.authProviders = providers;
    }

    if (email && (!userData.email || userData.email === '')) {
      updates.email = email.toLowerCase().trim();
    }

    if (phoneNumber && (!userData.phoneNumber || userData.phoneNumber === '')) {
      updates.phoneNumber = phoneNumber.replace(/[\s\-\(\)]/g, '');
    }

    updates.authProvider = providerType;
    updates.lastAuthProvider = providerType;
    updates.lastAuthAt = admin.firestore.FieldValue.serverTimestamp();

    if (Object.keys(updates).length > 0) {
      await userRef.update(updates);
    }
  }
}

/**
 * Cloud Function للتحقق من الحسابات الوهمية والمحظورة
 */
export const checkFakeAccount = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'يجب تسجيل الدخول'
    );
  }

  const { email, phoneNumber } = data;

  try {
    console.log('🔍 التحقق من الحسابات الوهمية');
    console.log('📧 Email:', email);
    console.log('📱 Phone:', phoneNumber);

    // التحقق من القائمة السوداء
    if (email) {
      const blacklistQuery = await db.collection('blacklist')
        .where('email', '==', email.toLowerCase().trim())
        .limit(1)
        .get();

      if (!blacklistQuery.empty) {
        console.log('❌ البريد الإلكتروني في القائمة السوداء');
        return { isFake: true, reason: 'email_blacklisted' };
      }
    }

    if (phoneNumber) {
      const normalizedPhone = phoneNumber.replace(/[\s\-\(\)]/g, '');
      const blacklistQuery = await db.collection('blacklist')
        .where('phoneNumber', '==', normalizedPhone)
        .limit(1)
        .get();

      if (!blacklistQuery.empty) {
        console.log('❌ رقم الهاتف في القائمة السوداء');
        return { isFake: true, reason: 'phone_blacklisted' };
      }
    }

    console.log('✅ الحساب ليس وهمياً');
    return { isFake: false };
  } catch (error) {
    console.error('❌ خطأ في التحقق من الحسابات الوهمية:', error);
    throw new functions.https.HttpsError(
      'internal',
      'حدث خطأ أثناء التحقق من الحسابات الوهمية'
    );
  }
});

/**
 * Cloud Function للحصول على معلومات طرق تسجيل الدخول المرتبطة
 */
export const getLinkedAuthProviders = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'يجب تسجيل الدخول'
    );
  }

  const { uid } = data;
  const targetUid = uid || context.auth.uid;

  try {
    console.log('🔍 الحصول على معلومات طرق تسجيل الدخول المرتبطة');
    console.log('🆔 UID:', targetUid);

    const linkingDoc = await db.collection('account_linking').doc(targetUid).get();

    if (linkingDoc.exists) {
      const linkingData = linkingDoc.data();
      console.log('✅ تم العثور على معلومات الربط');
      return {
        success: true,
        data: linkingData,
      };
    } else {
      console.log('ℹ️ لا توجد معلومات ربط');
      return {
        success: true,
        data: null,
      };
    }
  } catch (error) {
    console.error('❌ خطأ في الحصول على معلومات طرق تسجيل الدخول:', error);
    throw new functions.https.HttpsError(
      'internal',
      'حدث خطأ أثناء الحصول على معلومات طرق تسجيل الدخول'
    );
  }
});
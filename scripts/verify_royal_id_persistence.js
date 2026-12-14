/**
 * سكريبت التحقق من استمرارية الرقم المميز (Royal ID Persistence Verification)
 * نسخة JavaScript لتجنب مشاكل ts-node
 */

const admin = require('firebase-admin');

// تهيئة Firebase Admin باستخدام بيانات الاعتماد الافتراضية
if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

/**
 * التحقق من مستخدم واحد
 */
async function verifyUser(userId) {
  const userDoc = await db.collection('users').doc(userId).get();
  
  if (!userDoc.exists) {
    return {
      userId,
      royalId: 'N/A',
      assignmentSource: null,
      assignedAt: null,
      isSpecialId: false,
      issue: 'المستخدم غير موجود',
      recommendation: 'تحقق من UID المستخدم'
    };
  }

  const userData = userDoc.data();
  const royalId = userData['royalId']?.toString() || 'N/A';
  const assignmentSource = userData['royalIdAssignmentSource']?.toString() || null;
  const assignedAt = userData['royalIdAssignedAt'];
  const hasCustomId = userData['hasCustomId'] === true;

  let issue = null;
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
    const docId = assignmentSource.split('/')[1];
    const specialDoc = await db.collection('special_ids').doc(docId).get();
    
    if (specialDoc.exists) {
      const specialData = specialDoc.data();
      const isSold = specialData['isSold'] === true;
      const ownerUid = specialData['ownerUid'];

      if (!isSold) {
        issue = 'الرقم المميز محجوز في special_ids لكن isSold = false';
        recommendation = 'يجب أن يكون isSold = true للرقم المباع';
      }

      if (ownerUid !== userId) {
        issue = 'الرقم المميز محجوز لمستخدم آخر';
        recommendation = `ownerUid في special_ids هو ${ownerUid} بينما المستخدم الحالي هو ${userId}`;
      }
    } else {
      issue = 'مستند special_ids غير موجود';
      recommendation = 'تم حذف مستند الرقم المميز من المتجر';
    }
  }

  // التحقق من التزامن بين royalId و shortId
  const shortId = userData['shortId']?.toString();
  if (royalId !== shortId) {
    issue = 'عدم تطابق بين royalId و shortId';
    recommendation = `royalId: ${royalId}, shortId: ${shortId}`;
  }

  return {
    userId,
    royalId,
    assignmentSource,
    assignedAt,
    isSpecialId,
    issue,
    recommendation
  };
}

/**
 * التحقق من جميع المستخدمين الذين لديهم أرقام مميزة من المتجر
 */
async function verifyAllSpecialIdUsers() {
  console.log('🔍 جلب المستخدمين الذين لديهم أرقام مميزة من المتجر...');
  
  const snapshot = await db
    .collection('users')
    .where('royalIdAssignmentSource', '>=', 'special_ids/')
    .where('royalIdAssignmentSource', '<=', 'special_ids/\uf8ff')
    .get();

  console.log(`📊 تم العثور على ${snapshot.docs.length} مستخدم`);

  const results = [];

  for (const doc of snapshot.docs) {
    const result = await verifyUser(doc.id);
    results.push(result);
    
    if (result.issue) {
      console.log(`❌ ${doc.id}: ${result.issue}`);
      console.log(`   ${result.recommendation}`);
    } else {
      console.log(`✅ ${doc.id}: ${result.royalId} - سليم`);
    }
  }

  return results;
}

/**
 * التحقق من مستخدم محدد
 */
async function verifySpecificUser(userId) {
  console.log(`🔍 التحقق من المستخدم: ${userId}`);
  const result = await verifyUser(userId);
  
  console.log('\n📋 نتيجة التحقق:');
  console.log(`   UserID: ${result.userId}`);
  console.log(`   Royal ID: ${result.royalId}`);
  console.log(`   Assignment Source: ${result.assignmentSource}`);
  console.log(`   Assigned At: ${result.assignedAt ? result.assignedAt.toDate() : 'N/A'}`);
  console.log(`   Is Special ID: ${result.isSpecialId}`);
  
  if (result.issue) {
    console.log(`\n❌ مشكلة: ${result.issue}`);
    console.log(`   التوصية: ${result.recommendation}`);
  } else {
    console.log('\n✅ لا توجد مشاكل');
  }
}

/**
 * التحقق من جميع الأرقام المميزة في المتجر
 */
async function verifySpecialIdsCollection() {
  console.log('🔍 التحقق من مجموعة special_ids...');
  
  const snapshot = await db.collection('special_ids').get();
  console.log(`📊 تم العثور على ${snapshot.docs.length} رقم مميز في المتجر`);

  let issues = 0;

  for (const doc of snapshot.docs) {
    const data = doc.data();
    const isSold = data['isSold'] === true;
    const ownerUid = data['ownerUid'];
    const royalId = data['royalId'] || data['value'];

    if (isSold && ownerUid) {
      // التحقق من أن المالك لا يزال يملك الرقم
      const userDoc = await db.collection('users').doc(ownerUid).get();
      if (userDoc.exists) {
        const userData = userDoc.data();
        const userRoyalId = userData['royalId']?.toString();
        
        if (userRoyalId !== royalId) {
          console.log(`❌ ${doc.id}: الرقم ${royalId} مباع لـ ${ownerUid} لكن المستخدم يملك ${userRoyalId}`);
          issues++;
        }
      } else {
        console.log(`❌ ${doc.id}: الرقم ${royalId} مباع لمستخدم غير موجود ${ownerUid}`);
        issues++;
      }
    }
  }

  if (issues === 0) {
    console.log('✅ جميع الأرقام المميزة في المتجر سليمة');
  } else {
    console.log(`⚠️ تم العثور على ${issues} مشكلة`);
  }
}

/**
 * الدالة الرئيسية
 */
async function main() {
  const args = process.argv.slice(2);
  const command = args[0];

  console.log('🔧 بدء التحقق من استمرارية الرقم المميز...\n');

  try {
    switch (command) {
      case 'user':
        const userId = args[1];
        if (!userId) {
          console.error('❌ يرجى توفير UID المستخدم');
          process.exit(1);
        }
        await verifySpecificUser(userId);
        break;

      case 'all':
        await verifyAllSpecialIdUsers();
        break;

      case 'store':
        await verifySpecialIdsCollection();
        break;

      case 'full':
        console.log('🔍 التحقق الشامل...\n');
        await verifyAllSpecialIdUsers();
        console.log('\n' + '='.repeat(50) + '\n');
        await verifySpecialIdsCollection();
        break;

      default:
        console.log('📖 الاستخدام:');
        console.log('   node scripts/verify_royal_id_persistence.js user <userId>  - التحقق من مستخدم محدد');
        console.log('   node scripts/verify_royal_id_persistence.js all           - التحقق من جميع المستخدمين');
        console.log('   node scripts/verify_royal_id_persistence.js store         - التحقق من المتجر');
        console.log('   node scripts/verify_royal_id_persistence.js full          - التحقق الشامل');
        process.exit(1);
    }

    console.log('\n✅ اكتمل التحقق');
  } catch (error) {
    console.error('❌ خطأ:', error);
    process.exit(1);
  }
}

// تشغيل السكريبت
if (require.main === module) {
  main();
}

module.exports = { verifyUser, verifyAllSpecialIdUsers, verifySpecialIdsCollection };

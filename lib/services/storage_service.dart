// lib/services/storage_service.dart

import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:cross_file/cross_file.dart';

class StorageService {
  static final FirebaseStorage _storage = FirebaseStorage.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static String _currentUid() {
    final user = _auth.currentUser;
    if (user == null) throw Exception('المستخدم غير مسجل');
    return user.uid;
  }

  /// يحوّل مسارات Storage الخام (gs:// أو مسار نسبي مثل gifts/x.png)
  /// إلى رابط تحميل صالح، ويمرّر روابط http(s) كما هي.
  static Future<String> resolveMediaUrl(String url) async {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    try {
      final ref = url.startsWith('gs://')
          ? _storage.refFromURL(url)
          : _storage.ref(url);
      return await ref.getDownloadURL();
    } catch (_) {
      return url;
    }
  }

  /// 🏠 رفع صورة الغرفة الصوتية (تم تبسيط المسار لحل مشكلة الصلاحيات)
  /// يقبل File أو XFile على كل المنصات — تمرير XFile مباشرة يحل مشكلة الويب
  /// حيث File(image.path) لا يعمل.
  static Future<String> uploadRoomImage(dynamic imageFile) async {
    final fileName = 'room_${DateTime.now().millisecondsSinceEpoch}.jpg';
    // رفع الصورة إلى مجلد عام مسموح بالكتابة فيه للمسجلين
    final ref = _storage.ref().child('rooms_images').child(fileName);

    if (kIsWeb) {
      // Web: Use XFile from cross_file
      final xFile = imageFile is XFile ? imageFile : XFile((imageFile as File).path);
      final bytes = await xFile.readAsBytes();
      final uploadTask = await ref.putData(
          bytes, SettableMetadata(contentType: 'image/jpeg'));
      return await uploadTask.ref.getDownloadURL();
    } else {
      // Mobile: File أو XFile (نحوّله إلى File)
      final file = imageFile is File ? imageFile : File((imageFile as XFile).path);
      final uploadTask = await ref.putFile(
          file, SettableMetadata(contentType: 'image/jpeg'));
      return await uploadTask.ref.getDownloadURL();
    }
  }

  /// 🎨 رفع ثيم الروم الملكي وترجع رابط URL
  static Future<String> uploadRoomTheme(String themeName, dynamic file) async {
    String ext;
    if (file is XFile) {
      ext = file.name.split('.').last.toLowerCase();
    } else {
      ext = (file as File).path.split('.').last.toLowerCase();
    }
    final fileName = 'theme_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final path = 'room_themes/$fileName';
    return await _uploadFile(file, path, _getContentType(ext));
  }

  /// 🏆 رفع صورة البطولة وترجع رابط URL
  static Future<String> uploadTournamentImage(dynamic file) async {
    String ext;
    if (file is XFile) {
      ext = file.name.split('.').last.toLowerCase();
    } else {
      ext = (file as File).path.split('.').last.toLowerCase();
    }
    final fileName = 'tour_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final path = 'tournaments/$fileName';
    return await _uploadFile(file, path, _getContentType(ext));
  }

  /// 🖼️ رفع إطار ملكي وترجع رابط URL
  static Future<String> uploadAvatarFrame(String frameName, dynamic file) async {
    String ext;
    if (file is XFile) {
      ext = file.name.split('.').last.toLowerCase();
    } else {
      ext = (file as File).path.split('.').last.toLowerCase();
    }
    final fileName = 'frame_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final path = 'avatar_frames/$fileName';
    return await _uploadFile(file, path, _getContentType(ext));
  }

  /// Castle رفع شعار العائلة
  static Future<String> uploadFamilyLogo(
      String familyId, dynamic imageFile) async {
    final path = 'families/$familyId/logo.jpg';
    return await _uploadFile(imageFile, path, 'image/jpeg');
  }

  /// 🏅 رفع شارة العائلة
  static Future<String> uploadFamilyBadge(
      String badgeId, dynamic imageFile) async {
    final path = 'family_badges/$badgeId.jpg';
    return await _uploadFile(imageFile, path, 'image/jpeg');
  }

  /// 📸 رفع صور اليوميات
  static Future<String> uploadDailyPostImage(dynamic imageFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final path = 'daily_posts/$uid/$fileName';
    return await _uploadFile(imageFile, path, 'image/jpeg');
  }

  /// 🎥 رفع فيديو يومي وترجع رابط URL
  static Future<String> uploadDailyPostVideo(dynamic videoFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.mp4';
    final path = 'daily_posts/$uid/$fileName';
    return await _uploadFile(videoFile, path, 'video/mp4');
  }

  /// 🎥 رفع فيديو مخصص لترجع رابط URL
  static Future<String> uploadCustomVideo(dynamic videoFile, String folder) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.mp4';
    final path = '$folder/$uid/$fileName';
    return await _uploadFile(videoFile, path, 'video/mp4');
  }

  /// 🏷️ رفع صورة لقصة (Stories) — تحفظ تحت مسار `stories/<uid>/...`
  static Future<String> uploadStoryImage(dynamic imageFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final path = 'stories/$uid/$fileName';
    return await _uploadFile(imageFile, path, 'image/jpeg');
  }

  /// 🎬 رفع فيديو لقصة (Stories)
  static Future<String> uploadStoryVideo(dynamic videoFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.mp4';
    final path = 'stories/$uid/$fileName';
    return await _uploadFile(videoFile, path, 'video/mp4');
  }

  /// 🎙️ رفع ملف صوتي لليوميات
  static Future<String> uploadDailyPostAudio(dynamic audioFile) async {
    final uid = _currentUid();
    String ext;
    if (audioFile is XFile) {
      ext = audioFile.name.split('.').last.toLowerCase();
    } else {
      ext = (audioFile as File).path.split('.').last.toLowerCase();
    }
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
    final path = 'daily_posts/$uid/$fileName';
    return await _uploadFile(audioFile, path, _getContentType(ext));
  }

  /// مثل uploadStoryImage لكن يرجع خريطة تحتوي downloadUrl و storagePath (fullPath)
  static Future<Map<String, String>> uploadStoryImageWithPath(
      dynamic imageFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = _storage.ref().child('stories').child(uid).child(fileName);

    if (kIsWeb) {
      final xFile = imageFile is XFile
          ? imageFile
          : XFile((imageFile as File).path);
      final bytes = await xFile.readAsBytes();
      final task = await ref.putData(
          bytes, SettableMetadata(contentType: 'image/jpeg'));
      final url = await task.ref.getDownloadURL();
      return {'url': url, 'path': task.ref.fullPath};
    }
    final file = imageFile is File
        ? imageFile
        : File((imageFile as XFile).path);
    final task = await ref.putFile(
        file, SettableMetadata(contentType: 'image/jpeg'));
    final url = await task.ref.getDownloadURL();
    return {'url': url, 'path': task.ref.fullPath};
  }

  /// مثل uploadStoryVideo لكن يرجع downloadUrl و storagePath
  static Future<Map<String, String>> uploadStoryVideoWithPath(
      dynamic videoFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.mp4';
    final ref = _storage.ref().child('stories').child(uid).child(fileName);

    if (kIsWeb) {
      final xFile = videoFile is XFile
          ? videoFile
          : XFile((videoFile as File).path);
      final bytes = await xFile.readAsBytes();
      final task = await ref.putData(
          bytes, SettableMetadata(contentType: 'video/mp4'));
      final url = await task.ref.getDownloadURL();
      return {'url': url, 'path': task.ref.fullPath};
    }
    final file = videoFile is File
        ? videoFile
        : File((videoFile as XFile).path);
    final task = await ref.putFile(
        file, SettableMetadata(contentType: 'video/mp4'));
    final url = await task.ref.getDownloadURL();
    return {'url': url, 'path': task.ref.fullPath};
  }

  /// رفع صورة الملف الشخصي لأي مستخدم (للاستخدام من قبل الأدمن)
  static Future<String> uploadProfileImage(String uid, dynamic imageFile) async {
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final path = 'profile_pics/$uid/$fileName';
    return await _uploadFile(imageFile, path, 'image/jpeg');
  }

  /// 💬 رفع ملف دردشة (صورة/فيديو/ملف) لمسار الدردشة
  static Future<String> uploadMessageFile(
      String chatId, String messageId, dynamic file, String ext) async {
    final uid = _currentUid();
    final fileName = '$messageId.$ext';
    final path = 'chats/$chatId/$uid/$fileName';
    return await _uploadFile(file, path, _getContentType(ext));
  }

  /// 🎬 رفع ريلز منفصل عن فيديوهات اليوميات (يدعم الويب والموبايل بفعالية)
  static Future<Map<String, String>> uploadReelVideo(
    dynamic videoFile, {
    void Function(double)? onProgress,
  }) async {
    final uid = _currentUid();
    String extension = 'mp4';
    if (videoFile is XFile) {
      final name = videoFile.name;
      if (name.contains('.')) extension = name.split('.').last.toLowerCase();
    } else if (videoFile is File) {
      final path = videoFile.path;
      if (path.contains('.')) extension = path.split('.').last.toLowerCase();
    }
    if (extension.isEmpty || extension.length > 10) extension = 'mp4';

    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';
    final path = 'reels/$uid/$fileName';
    final ref = _storage.ref().child(path);
    final String contentType = extension == 'mov' ? 'video/quicktime' : 'video/mp4';

    if (kIsWeb) {
      final bytes = videoFile is XFile
          ? await videoFile.readAsBytes()
          : await (videoFile as File).readAsBytes();
      onProgress?.call(0.1);
      final uploadTask = ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );
      uploadTask.snapshotEvents.listen((snapshot) {
        final total = snapshot.totalBytes;
        if (total > 0) onProgress?.call(snapshot.bytesTransferred / total);
      });
      final task = await uploadTask;
      onProgress?.call(1.0);
      return {'url': await task.ref.getDownloadURL(), 'path': task.ref.fullPath};
    } else {
      File file;
      if (videoFile is File) {
        file = videoFile;
      } else if (videoFile is XFile) {
        file = File(videoFile.path);
      } else {
        throw Exception('نوع الملف غير مدعوم: ${videoFile.runtimeType}');
      }

      if (!await file.exists()) {
        throw Exception('ملف الفيديو غير موجود في المسار: ${file.path}');
      }

      final uploadTask = ref.putFile(
        file,
        SettableMetadata(contentType: contentType),
      );
      uploadTask.snapshotEvents.listen((snapshot) {
        final total = snapshot.totalBytes;
        if (total > 0) onProgress?.call(snapshot.bytesTransferred / total);
      });
      final task = await uploadTask;
      onProgress?.call(1.0);
      return {'url': await task.ref.getDownloadURL(), 'path': task.ref.fullPath};
    }
  }

  static Future<void> deleteReelVideo(String storagePath) async {
    if (storagePath.isEmpty) return;
    await _storage.ref(storagePath).delete();
  }

  /// 🖼️ رفع صورة مصغرة للريلز
  static Future<String> uploadReelThumbnail(dynamic imageFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final path = 'reels/$uid/thumbnails/$fileName';
    return await _uploadFile(imageFile, path, 'image/jpeg');
  }

  /// مثل uploadReelThumbnail لكن يرجع downloadUrl و storagePath
  static Future<Map<String, String>> uploadReelThumbnailWithPath(
      dynamic imageFile) async {
    final uid = _currentUid();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = _storage
        .ref()
        .child('reels')
        .child(uid)
        .child('thumbnails')
        .child(fileName);
    if (imageFile is XFile) {
      final bytes = await imageFile.readAsBytes();
      final task = await ref.putData(
          bytes, SettableMetadata(contentType: 'image/jpeg'));
      return {'url': await task.ref.getDownloadURL(), 'path': task.ref.fullPath};
    }
    final task = await ref.putFile(
        imageFile as File, SettableMetadata(contentType: 'image/jpeg'));
    return {'url': await task.ref.getDownloadURL(), 'path': task.ref.fullPath};
  }

  /// حذف ملف من Storage انطلاقاً من رابط التحميل الخاص به
  static Future<void> deleteFileByUrl(String url) async {
    if (url.isEmpty) return;
    try {
      final uri = Uri.parse(url);
      final segments = uri.pathSegments;
      final oIndex = segments.indexOf('o');
      if (oIndex >= 0 && oIndex + 1 < segments.length) {
        final path = Uri.decodeComponent(
            segments.sublist(oIndex + 1).join('/'));
        await _storage.ref(path).delete();
      }
    } catch (e) {
      debugPrint('Error deleting file by url: $e');
    }
  }

  static String _getContentType(String ext) {
    switch (ext.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'svg':
        return 'image/svg+xml';
      case 'json':
        return 'application/json';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'm4a':
        return 'audio/m4a';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'application/octet-stream';
    }
  }

  /// 🍎 دالة مساعدة لرفع الملفات (تدعم الويب والموبايل)
  static Future<String> _uploadFile(dynamic file, String path, String contentType) async {
    try {
      final ref = _storage.ref().child(path);
      
      if (kIsWeb) {
        // Web: Only use XFile
        if (file is XFile) {
          final bytes = await file.readAsBytes();
          debugPrint('📤 Web: Uploading file to $path, size: ${bytes.length} bytes');
          final uploadTask = await ref.putData(bytes, SettableMetadata(contentType: contentType));
          final url = await uploadTask.ref.getDownloadURL();
          debugPrint('✅ Web: Upload successful, URL: $url');
          return url;
        } else {
          throw Exception('Web requires XFile type, got ${file.runtimeType}');
        }
      } else {
        // Mobile: Use File or XFile
        File targetFile;
        if (file is File) {
          targetFile = file;
        } else if (file is XFile) {
          targetFile = File(file.path);
        } else {
          throw Exception('Mobile requires File or XFile type, got ${file.runtimeType}');
        }
        
        debugPrint('📤 Mobile: Uploading file to $path');
        final uploadTask = await ref.putFile(targetFile, SettableMetadata(contentType: contentType));
        final url = await uploadTask.ref.getDownloadURL();
        debugPrint('✅ Mobile: Upload successful, URL: $url');
        return url;
      }
    } catch (e) {
      debugPrint('❌ Error uploading file to $path: $e');
      rethrow;
    }
  }

  StorageService._();
}

/// تخمين نوع MIME من امتداد اسم الملف — مطلوب لأن putData()
/// يرفع بـ application/octet-stream وقواعد Storage ترفضه.
String guessUploadMimeType(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  const map = {
    'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
    'gif': 'image/gif', 'webp': 'image/webp', 'bmp': 'image/bmp',
    'mp4': 'video/mp4', 'mov': 'video/quicktime', 'webm': 'video/webm',
    'avi': 'video/x-msvideo', 'mkv': 'video/x-matroska',
    'mp3': 'audio/mpeg', 'wav': 'audio/wav', 'ogg': 'audio/ogg',
    'm4a': 'audio/mp4', 'aac': 'audio/aac',
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'txt': 'text/plain', 'zip': 'application/zip',
  };
  return map[ext] ?? 'application/octet-stream';
}

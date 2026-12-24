import 'package:cloud_firestore/cloud_firestore.dart';
import 'privacy_model.dart';

class ReelModel {
  final String id;
  final String authorId;
  final String authorName;
  final String authorPic;
  final String videoUrl;
  final String? thumbnailUrl;
  final String? thumbnailStoragePath;
  final String? storagePath;
  final String caption;
  final DateTime createdAt;
  final List<String> likes;
  final List<String> savedBy;
  final List<String> viewers;
  final int commentCount;
  final int shareCount;
  final int viewCount;
  final bool isVip;
  final PrivacyLevel privacy;

  const ReelModel({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorPic,
    required this.videoUrl,
    this.thumbnailUrl,
    this.thumbnailStoragePath,
    this.storagePath,
    this.caption = '',
    required this.createdAt,
    this.likes = const [],
    this.savedBy = const [],
    this.viewers = const [],
    this.commentCount = 0,
    this.shareCount = 0,
    this.viewCount = 0,
    this.isVip = false,
    this.privacy = PrivacyLevel.public,
  });

  factory ReelModel.fromMap(Map<String, dynamic> data, String documentId) {
    return ReelModel(
      id: documentId,
      authorId: data['authorId']?.toString() ?? '',
      authorName: data['authorName']?.toString() ?? 'مستخدم ملكي',
      authorPic: data['authorPic']?.toString() ?? '',
      videoUrl: data['videoUrl']?.toString() ?? '',
      thumbnailUrl: data['thumbnailUrl']?.toString(),
      thumbnailStoragePath: data['thumbnailStoragePath']?.toString(),
      storagePath: data['storagePath']?.toString(),
      caption: data['caption']?.toString() ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      likes: List<String>.from(data['likes'] ?? const []),
      savedBy: List<String>.from(data['savedBy'] ?? const []),
      viewers: List<String>.from(data['viewers'] ?? const []),
      commentCount: (data['commentCount'] as num?)?.toInt() ?? 0,
      shareCount: (data['shareCount'] as num?)?.toInt() ?? 0,
      viewCount: (data['viewCount'] as num?)?.toInt() ?? 0,
      isVip: data['isVip'] == true,
      privacy: PrivacyLevelExtension.fromString(data['privacy']?.toString() ?? 'public'),
    );
  }

  ReelModel copyWith({List<String>? viewers}) {
    return ReelModel(
      id: id,
      authorId: authorId,
      authorName: authorName,
      authorPic: authorPic,
      videoUrl: videoUrl,
      thumbnailUrl: thumbnailUrl,
      thumbnailStoragePath: thumbnailStoragePath,
      storagePath: storagePath,
      caption: caption,
      createdAt: createdAt,
      likes: List<String>.from(likes),
      savedBy: List<String>.from(savedBy),
      viewers: viewers ?? List<String>.from(this.viewers),
      commentCount: commentCount,
      shareCount: shareCount,
      viewCount: viewCount,
      isVip: isVip,
      privacy: privacy,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'authorId': authorId,
      'authorName': authorName,
      'authorPic': authorPic,
      'videoUrl': videoUrl,
      'thumbnailUrl': thumbnailUrl,
      'thumbnailStoragePath': thumbnailStoragePath,
      'storagePath': storagePath,
      'caption': caption,
      'createdAt': Timestamp.fromDate(createdAt),
      'likes': likes,
      'savedBy': savedBy,
      'viewers': viewers,
      'commentCount': commentCount,
      'shareCount': shareCount,
      'viewCount': viewCount,
      'isVip': isVip,
      'privacy': privacy.value,
    };
  }
}

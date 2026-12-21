import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class ActiveTitleDisplay extends StatelessWidget {
  const ActiveTitleDisplay({
    super.key,
    required this.titleId,
    required this.imageUrl,
    required this.imageWidth,
    required this.imageHeight,
  });

  final String? titleId;
  final String? imageUrl;
  final double imageWidth;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    final titleId = this.titleId;
    if (imageUrl?.isNotEmpty == true || titleId == null || titleId.isEmpty) {
      return _buildTitle(imageUrl ?? '');
    }

    return StableStreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('titles').doc(titleId).snapshots(),
      builder: (context, snapshot) {
        final catalogImageUrl = snapshot.data?.data()?['imageUrl'] as String?;
        return _buildTitle(catalogImageUrl ?? '');
      },
    );
  }

  Widget _buildTitle(String resolvedImageUrl) {
    if (resolvedImageUrl.isEmpty) return const SizedBox.shrink();
    return SmartNetworkImage(
      resolvedImageUrl,
      width: imageWidth,
      height: imageHeight,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) =>
          SizedBox(width: imageWidth, height: imageHeight),
    );
  }
}
import 'package:flutter/material.dart';
import '../../models/reel_model.dart';
import '../../services/firestore_service.dart';
import 'reels_feed_page.dart';

class ReelsViewer extends StatelessWidget {
  final List<ReelModel> reels;
  final int initialIndex;

  const ReelsViewer({
    super.key,
    required this.reels,
    this.initialIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        top: false,
        child: ReelsVerticalViewer(
          reels: reels,
          initialIndex: initialIndex,
          firestore: FirestoreService(),
        ),
      ),
    );
  }
}

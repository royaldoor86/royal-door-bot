import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../widgets/app_network_image.dart';

class TopRoomsPage extends StatefulWidget {
  const TopRoomsPage({super.key});

  @override
  State<TopRoomsPage> createState() => _TopRoomsPageState();
}

class _TopRoomsPageState extends State<TopRoomsPage> {
  static const Duration _roundDuration = Duration(days: 7);
  static const int _historyDays = 35;
  static const Color _gold = Color(0xFFFFD56A);
  static const Color _panel = Color(0xFF202638);

  Timer? _ticker;
  bool _isLoading = true;
  bool _showHistory = false;
  bool _showSupporters = false;
  bool _showMonthly = false;
  String? _error;
  DateTime _now = DateTime.now();
  List<_RoomScore> _currentScores = [];
  List<_RoomScore> _monthlyScores = [];
  List<_RoundScores> _roundHistory = [];

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    unawaited(_loadScores());
  }

  DateTime _roundStart(DateTime date) {
    final baghdad = date.toUtc().add(const Duration(hours: 3));
    final daysSinceSaturday = (baghdad.weekday + 1) % 7;
    final saturdayMidnight = DateTime.utc(
      baghdad.year,
      baghdad.month,
      baghdad.day - daysSinceSaturday,
    );
    return saturdayMidnight.subtract(const Duration(hours: 3));
  }

  DateTime _monthStart(DateTime date) {
    final baghdad = date.toUtc().add(const Duration(hours: 3));
    return DateTime.utc(baghdad.year, baghdad.month, 1)
        .subtract(const Duration(hours: 3));
  }

  DateTime _nextMonthStart(DateTime date) {
    final baghdad = date.toUtc().add(const Duration(hours: 3));
    return DateTime.utc(baghdad.year, baghdad.month + 1, 1)
        .subtract(const Duration(hours: 3));
  }

  Future<void> _loadScores() async {
    if (FirebaseAuth.instance.currentUser == null) {
      setState(() {
        _isLoading = false;
        _error = 'سجّل الدخول لعرض ترتيب الرومات';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final now = DateTime.now();
      final currentStart = _roundStart(now);
      final monthStart = _monthStart(now);
      final historyStart =
          currentStart.subtract(const Duration(days: _historyDays));
      final firestore = FirebaseFirestore.instance;
      final results = await Future.wait([
        firestore
            .collection('sent_gifts')
            .where('sentAt',
                isGreaterThanOrEqualTo: Timestamp.fromDate(historyStart))
            .orderBy('sentAt', descending: true)
            .limit(5000)
            .get(),
        firestore.collection('rooms').limit(1000).get(),
      ]);
      final gifts = results[0];
      final rooms = results[1];
      final roomData = <String, Map<String, dynamic>>{
        for (final doc in rooms.docs) doc.id: doc.data(),
      };

      final current = <String, _RoomScore>{};
      final monthly = <String, _RoomScore>{};
      final history = <int, _RoundScores>{};
      for (final gift in gifts.docs) {
        final data = gift.data();
        final sentAt = data['sentAt'];
        if (sentAt is! Timestamp) continue;
        final sentDate = sentAt.toDate();
        final roundStart = _roundStart(sentDate);
        final roomId = data['roomId']?.toString() ?? '';
        final senderId = data['senderId']?.toString() ?? '';
        if (roomId.isEmpty || senderId.isEmpty) continue;

        final room = roomData[roomId] ?? const <String, dynamic>{};
        final roomName = room['name']?.toString().trim().isNotEmpty == true
            ? room['name'].toString()
            : 'غرفة ملكية';
        final roomScore = _RoomScore(
          roomId: roomId,
          roomName: roomName,
          ownerId: room['ownerId']?.toString() ?? '',
          displayId: _roomDisplayId(room, roomId),
          roomImage: _firstImageUrl([
            room['roomImage'],
            room['image'],
            room['coverImage'],
            room['roomCover'],
            room['imageUrl'],
          ]),
        );
        final amount = (data['totalCost'] as num?)?.toInt() ?? 0;
        final giftCount = (data['count'] as num?)?.toInt() ?? 1;
        final supporterName = data['senderName']?.toString() ?? 'مستخدم';

        if (!sentDate.isBefore(monthStart)) {
          monthly
              .putIfAbsent(roomId, () => roomScore)
              .addGift(senderId, amount, giftCount);
        }
        if (roundStart.isAtSameMomentAs(currentStart)) {
          final score = current.putIfAbsent(roomId, () => roomScore);
          score.addGift(senderId, amount, giftCount);
        } else if (roundStart.isBefore(currentStart)) {
          final key = roundStart.millisecondsSinceEpoch;
          final round = history.putIfAbsent(
            key,
            () => _RoundScores(start: roundStart),
          );
          round.rooms
              .putIfAbsent(roomId, () => roomScore)
              .addGift(senderId, amount, giftCount);
          round.supporters
              .putIfAbsent(
                senderId,
                () => _SupporterScore(
                  uid: senderId,
                  name: supporterName,
                ),
              )
              .addGift(roomName, amount, giftCount);
        }
      }

      final sortedCurrent = current.values.toList()
        ..sort((a, b) => b.score.compareTo(a.score));
      final sortedMonthly = monthly.values.toList()
        ..sort((a, b) => b.score.compareTo(a.score));
      final sortedHistory = history.values.toList()
        ..sort((a, b) => b.start.compareTo(a.start));
      final profileIds = <String>{
        ...sortedCurrent.take(30).map((score) => score.ownerId),
        ...sortedMonthly.take(30).map((score) => score.ownerId),
        for (final round in sortedHistory.take(10))
          ...round.rooms.values.map((score) => score.ownerId),
      }..removeWhere((id) => id.isEmpty);
      for (final round in sortedHistory.take(10)) {
        final supporters = round.supporters.values.toList()
          ..sort((a, b) => b.score.compareTo(a.score));
        profileIds.addAll(supporters.take(20).map((item) => item.uid));
      }
      var profiles = <String, UserModel>{};
      try {
        profiles = await FirestoreService()
            .getPublicUserProfiles(profileIds.take(100).toList());
      } catch (_) {
        // Scores still render if optional public profile enrichment is offline.
      }
      _applyProfiles(sortedCurrent, profiles);
      _applyProfiles(sortedMonthly, profiles);
      for (final round in sortedHistory) {
        _applyProfiles(round.rooms.values.toList(), profiles);
        for (final supporter in round.supporters.values) {
          final profile = profiles[supporter.uid];
          if (profile != null) {
            supporter.photoUrl = profile.profilePic;
            supporter.name = profile.name;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _now = now;
        _currentScores = sortedCurrent;
        _monthlyScores = sortedMonthly;
        _roundHistory = sortedHistory.take(10).toList();
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل الترتيب: $error';
        _isLoading = false;
      });
    }
  }

  void _applyProfiles(
      List<_RoomScore> scores, Map<String, UserModel> profiles) {
    for (final score in scores) {
      final profile = profiles[score.ownerId];
      if (profile != null) {
        score.ownerName = profile.name;
        score.ownerPhoto = profile.profilePic;
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatCount(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
    return value.toString();
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  String _formatDate(DateTime date) {
    final baghdad = date.toUtc().add(const Duration(hours: 3));
    return '${baghdad.year}/${baghdad.month.toString().padLeft(2, '0')}/${baghdad.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final roundEnd = _roundStart(_now).add(_roundDuration);
    final remaining = roundEnd.difference(_now);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF091725),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF172A35), Color(0xFF11182D), Color(0xFF17132B)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: _gold),
                        )
                      : _error != null
                          ? _buildError()
                          : _showHistory
                              ? _buildHistory()
                              : _buildCurrentRound(remaining),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: () => setState(() => _showHistory = !_showHistory),
            icon: Icon(
                _showHistory ? Icons.emoji_events_outlined : Icons.history),
            label: Text(_showHistory ? 'الترتيب' : 'السجل'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _gold,
              side: BorderSide(color: _gold.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  _showHistory ? 'سجل التوبات' : 'توب الرومات',
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  _showHistory
                      ? 'أبطال الجولات السابقة'
                      : 'أكثر الرومات دعماً ونشاطاً',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon:
                const Icon(Icons.chevron_right_rounded, color: _gold, size: 32),
            tooltip: 'رجوع',
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentRound(Duration remaining) {
    final scores = _showMonthly ? _monthlyScores : _currentScores;
    return RefreshIndicator(
      onRefresh: _loadScores,
      color: _gold,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                _historyToggle('الأسبوع', !_showMonthly,
                    () => setState(() => _showMonthly = false)),
                _historyToggle('الشهر', _showMonthly,
                    () => setState(() => _showMonthly = true)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _gold.withValues(alpha: 0.24)),
            ),
            child: Text(
              _showMonthly
                  ? 'جائزة أعلى مجموع هدايا الشهر: 1000 نقطة و1000 نجمة، مع إطار ولقب وزخرفة وإطار عسكري عشوائي واستحقاق عائلة مجاني.'
                  : 'جائزة متصدر الأسبوع: 100 نقطة و100 نجمة. يبدأ الأسبوع السبت 00:00 بتوقيت بغداد.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: _gold, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _gold.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, color: _gold, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _showMonthly ? 'ينتهي الشهر خلال' : 'تنتهي الجولة خلال',
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
                Text(
                  _formatDuration(_showMonthly
                      ? _nextMonthStart(_now).difference(_now)
                      : remaining),
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          if (scores.isEmpty)
            _emptyState(_showMonthly
                ? 'لا توجد هدايا مسجلة هذا الشهر بعد'
                : 'لا توجد هدايا مسجلة في هذه الجولة بعد')
          else ...[
            _buildPodium(scores),
            const SizedBox(height: 18),
            for (var index = 3; index < scores.length; index++)
              _buildRoomRow(
                scores[index],
                index + 1,
                maxScore: scores.first.score,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPodium(List<_RoomScore> scores) {
    final top = scores.take(3).toList();
    return SizedBox(
      height: 350,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final item in [
            if (top.length > 1) (score: top[1], rank: 2),
            (score: top[0], rank: 1),
            if (top.length > 2) (score: top[2], rank: 3),
          ])
            Expanded(child: _podiumEntry(item.score, item.rank)),
        ],
      ),
    );
  }

  Widget _podiumEntry(_RoomScore score, int rank) {
    final color = rank == 1
        ? _gold
        : rank == 2
            ? const Color(0xFFD8E1EA)
            : const Color(0xFFDB9868);
    final podiumHeight = rank == 1
        ? 122.0
        : rank == 2
            ? 88.0
            : 70.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Icon(Icons.workspace_premium_rounded,
            color: color, size: rank == 1 ? 36 : 27),
        const SizedBox(height: 6),
        _avatar(
            score.ownerPhoto.isNotEmpty ? score.ownerPhoto : score.roomImage,
            radius: rank == 1 ? 39 : 32,
            color: color),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            score.roomName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ),
        if (score.displayId.isNotEmpty)
          Text(
            '#${score.displayId}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: color.withValues(alpha: 0.9),
                fontWeight: FontWeight.w700,
                fontSize: 10),
          ),
        Text(
          _formatCount(score.score),
          style: TextStyle(
              color: color, fontWeight: FontWeight.w900, fontSize: 17),
        ),
        const SizedBox(height: 8),
        Container(
          height: podiumHeight,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color.withValues(alpha: 0.42), const Color(0xFF121829)],
            ),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Center(
            child: Text('#$rank',
                style: TextStyle(
                    color: color, fontSize: 32, fontWeight: FontWeight.w900)),
          ),
        ),
      ],
    );
  }

  Widget _buildRoomRow(
    _RoomScore score,
    int rank, {
    required int maxScore,
  }) {
    final progress =
        maxScore > 0 ? (score.score / maxScore).clamp(0.0, 1.0) : 0.0;
    final rankColor = rank == 1
        ? _gold
        : rank == 2
            ? const Color(0xFFD8E1EA)
            : rank == 3
                ? const Color(0xFFDB9868)
                : Colors.white54;
    final roomCover = score.roomImage.trim();
    final fallbackPhoto = score.ownerPhoto.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [
            rankColor.withValues(alpha: rank <= 3 ? 0.12 : 0.07),
            const Color(0xFF172033).withValues(alpha: 0.92),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: rankColor.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: rankColor,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 9),
          _roomCoverAvatar(
            roomCover.isNotEmpty ? roomCover : fallbackPhoto,
            fallbackImage: roomCover.isNotEmpty ? fallbackPhoto : null,
            radius: 27,
            borderColor: rankColor,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        score.roomName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatCount(score.score),
                      style: TextStyle(
                        color: rankColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(Icons.emoji_events_rounded,
                        color: rankColor, size: 15),
                  ],
                ),
                if (score.displayId.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '#${score.displayId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: rankColor.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 6,
                    child: LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.white.withValues(alpha: 0.10),
                      valueColor: AlwaysStoppedAnimation<Color>(rankColor),
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    _statChip(Icons.card_giftcard_rounded,
                        _formatCount(score.giftCount), const Color(0xFFFF79AA)),
                    const SizedBox(width: 5),
                    _statChip(
                        Icons.groups_2_rounded,
                        _formatCount(score.supporters.length),
                        const Color(0xFF63D6E4)),
                    const Spacer(),
                    Text(
                      '${(progress * 100).round()}%',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statChip(IconData icon, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(width: 4),
          Icon(icon, size: 12, color: color),
        ],
      ),
    );
  }

  Widget _roomCoverAvatar(
    String imageUrl, {
    String? fallbackImage,
    required double radius,
    required Color borderColor,
  }) {
    Widget image(String url, {Widget? fallback}) {
      if (url.isEmpty) {
        return fallback ??
            const Icon(Icons.meeting_room_rounded,
                color: Colors.white54, size: 23);
      }
      final errorWidget = fallback ??
          const Icon(Icons.meeting_room_rounded,
              color: Colors.white54, size: 23);
      if (url.startsWith('assets/')) {
        return Image.asset(
          url,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => errorWidget,
        );
      }
      return SmartCachedImage(
        imageUrl: url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorWidget: (context, url, error) => errorWidget,
      );
    }

    final fallback = fallbackImage == null || fallbackImage.isEmpty
        ? null
        : image(fallbackImage);
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [borderColor, borderColor.withValues(alpha: 0.28)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        boxShadow: [
          BoxShadow(
            color: borderColor.withValues(alpha: 0.18),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0xFF152033),
        child: ClipOval(
          child: SizedBox(
            width: radius * 2,
            height: radius * 2,
            child: image(imageUrl, fallback: fallback),
          ),
        ),
      ),
    );
  }

  String _firstImageUrl(List<dynamic> candidates) {
    for (final candidate in candidates) {
      final value = candidate?.toString().trim() ?? '';
      if (value.startsWith('assets/')) return value;
      final uri = Uri.tryParse(value);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
        return value;
      }
    }
    return '';
  }

  String _roomDisplayId(Map<String, dynamic> room, String docId) {
    for (final key in const ['roomDisplayId', 'shortId', 'royalId']) {
      final value = (room[key] ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return docId.length > 8 ? docId.substring(0, 8) : docId;
  }

  Widget _buildHistory() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                _historyToggle('سجل الرومات', !_showSupporters,
                    () => setState(() => _showSupporters = false)),
                _historyToggle('سجل الداعمين', _showSupporters,
                    () => setState(() => _showSupporters = true)),
              ],
            ),
          ),
        ),
        Expanded(
          child: _roundHistory.isEmpty
              ? _emptyState('لا يوجد سجل للجولات السابقة')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: _roundHistory.length,
                  itemBuilder: (context, index) => _buildRoundCard(
                    _roundHistory[index],
                    index + 1,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _historyToggle(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? _gold : Colors.transparent,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? const Color(0xFF251A0C) : Colors.white70,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoundCard(_RoundScores round, int roundNumber) {
    final rooms = round.rooms.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    final supporters = round.supporters.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    final leader = rooms.isEmpty ? null : rooms.first;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _panel.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _gold.withValues(alpha: 0.28)),
      ),
      child: ExpansionTile(
        iconColor: _gold,
        collapsedIconColor: Colors.white60,
        leading: const Icon(Icons.emoji_events_rounded, color: _gold),
        title: Text(
          'جولة $roundNumber  ·  ${_formatDate(round.start)}',
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          _showSupporters
              ? '${supporters.length} داعم'
              : leader == null
                  ? 'لا توجد نتائج'
                  : '${leader.roomName}  ·  ${_formatCount(leader.score)} نقطة',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
        children: [
          if (_showSupporters)
            for (var i = 0; i < supporters.take(10).length; i++)
              _buildSupporterRow(supporters[i], i + 1)
          else
            for (var i = 0; i < rooms.take(10).length; i++)
              _buildRoomRow(
                rooms[i],
                i + 1,
                maxScore: leader?.score ?? 0,
              ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildSupporterRow(_SupporterScore score, int rank) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          Text(_formatCount(score.score),
              style:
                  const TextStyle(color: _gold, fontWeight: FontWeight.bold)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(score.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                Text(
                    '${score.giftCount} هدية  ·  ${score.roomNames.join('، ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Colors.white54, fontSize: 10)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _avatar(score.photoUrl, radius: 22, color: _gold),
          const SizedBox(width: 10),
          Text('$rank', style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _avatar(String? photo,
      {required double radius, required Color color}) {
    final hasPhoto = photo != null && photo.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.8), width: 1.5),
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white10,
        backgroundImage:
            hasPhoto ? CachedNetworkImageProvider(photo) : null,
        child:
            hasPhoto ? null : const Icon(Icons.person, color: Colors.white54),
      ),
    );
  }

  Widget _emptyState(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_outlined,
                  color: Colors.white30, size: 48),
              const SizedBox(height: 12),
              Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white60)),
            ],
          ),
        ),
      );

  Widget _buildError() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _loadScores,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
}

class _RoomScore {
  _RoomScore({
    required this.roomId,
    required this.roomName,
    required this.ownerId,
    required this.roomImage,
    this.displayId = '',
  });

  final String roomId;
  final String roomName;
  final String ownerId;
  final String roomImage;
  final String displayId;
  String ownerName = '';
  String ownerPhoto = '';
  int score = 0;
  int giftCount = 0;
  final Set<String> supporters = {};

  void addGift(String senderId, int amount, int count) {
    score += amount;
    giftCount += count;
    supporters.add(senderId);
  }
}

class _RoundScores {
  _RoundScores({required this.start});

  final DateTime start;
  final Map<String, _RoomScore> rooms = {};
  final Map<String, _SupporterScore> supporters = {};
}

class _SupporterScore {
  _SupporterScore({required this.uid, required this.name});

  final String uid;
  String name;
  String photoUrl = '';
  int score = 0;
  int giftCount = 0;
  final Set<String> roomNames = {};

  void addGift(String roomName, int amount, int count) {
    score += amount;
    giftCount += count;
    roomNames.add(roomName);
  }
}

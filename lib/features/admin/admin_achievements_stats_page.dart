import 'package:flutter/material.dart';
import '../../services/achievements_service.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

/// صفحة سجل الإنجازات والإحصائيات الإدارية
class AdminAchievementsStatsPage extends StatelessWidget {
  const AdminAchievementsStatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل الإنجازات والإحصائيات'),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: AchievementsService().fetchAdminAchievementsStats(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('حدث خطأ: ${snapshot.error}'));
          }
          final data = snapshot.data ?? {};
          final achievements = data['achievements'] as List<dynamic>? ?? [];
          final stats = data['stats'] as Map<String, dynamic>? ?? {};
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('إحصائيات عامة:',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final cardWidth =
                          (constraints.maxWidth - 24) / 3;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: stats.entries
                            .map((e) => SizedBox(
                                  width: cardWidth,
                                  child: Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(e.key,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.white70)),
                                          const SizedBox(height: 6),
                                          Text(e.value.toString(),
                                              style: const TextStyle(
                                                  fontSize: 18,
                                                  fontWeight:
                                                      FontWeight.bold)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ))
                            .toList(),
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Text('سجل الإنجازات:',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.3, spacing: 10),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final a = achievements[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(a['title'] ?? '',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                              ),
                              const SizedBox(height: 4),
                              Text(a['description'] ?? '',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: Colors.white54)),
                              const SizedBox(height: 6),
                              Text('عدد المستخدمين: ${a['usersCount'] ?? 0}',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.amber)),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: achievements.length,
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          );
        },
      ),
    );
  }
}

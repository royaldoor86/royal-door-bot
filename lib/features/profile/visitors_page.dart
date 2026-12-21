import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/firestore_service.dart';
import '../../models/user_model.dart';
import 'user_details_view_page.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class VisitorsPage extends StatelessWidget {
  const VisitorsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final firestoreService = FirestoreService();
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF020617),
        body: Center(
          child:
              Text('يرجى تسجيل الدخول', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF07111F),
        appBar: AppBar(
          title: const Text('زوار الملف الملكي',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          centerTitle: true,
          backgroundColor: const Color(0xFF0B1B2E),
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: StableStreamBuilder<List<UserModel>>(
          stream: firestoreService.streamVisitors(user.uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: Colors.amber));
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'تعذر تحميل الزوار: ${snapshot.error}',
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final visitors = snapshot.data ?? [];

            return Stack(
              children: [
                const Positioned(
                  top: -80,
                  right: -70,
                  child: _GlowOrb(color: Color(0xFFDAA520), size: 220),
                ),
                const Positioned(
                  bottom: 80,
                  left: -100,
                  child: _GlowOrb(color: Color(0xFF168AAD), size: 240),
                ),
                if (visitors.isEmpty)
                  const Center(
                    child: Text('لا يوجد زوار لملفك الشخصي حالياً',
                        style: TextStyle(color: Colors.white38)),
                  )
                else
                  ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                    itemCount: visitors.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final visitor = visitors[index];
                      return _VisitorCard(
                        visitor: visitor,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => UserDetailsViewPage(user: visitor),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _VisitorCard extends StatelessWidget {
  final UserModel visitor;
  final VoidCallback onTap;

  const _VisitorCard({required this.visitor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF10233A).withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        splashColor: const Color(0xFFDAA520).withValues(alpha: 0.14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFDAA520).withValues(alpha: 0.10),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFE2B84B).withValues(alpha: 0.8),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFE2B84B).withValues(alpha: 0.28),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: CircleAvatar(
                  radius: 29,
                  backgroundColor: Colors.white10,
                  backgroundImage: visitor.profilePic.isNotEmpty
                      ? NetworkImage(visitor.profilePic)
                      : null,
                  child: visitor.profilePic.isEmpty
                      ? const Icon(Icons.person, color: Colors.white38)
                      : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      visitor.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.visibility_outlined,
                            size: 14,
                            color:
                                const Color(0xFFE2B84B).withValues(alpha: 0.9)),
                        const SizedBox(width: 5),
                        const Text('زار ملفك الملكي',
                            style:
                                TextStyle(color: Colors.white54, fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_left_rounded,
                  color: const Color(0xFFE2B84B).withValues(alpha: 0.85),
                  size: 25),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowOrb({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.04),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.16), blurRadius: 90),
          ],
        ),
      ),
    );
  }
}

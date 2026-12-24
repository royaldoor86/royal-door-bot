import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../features/profile/daily_rewards_page.dart';

class DailyRewardPopup extends StatelessWidget {
  final Map<String, dynamic> nextReward;

  const DailyRewardPopup({super.key, required this.nextReward});

  static void show(BuildContext context, Map<String, dynamic> reward) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '',
      barrierColor: Colors.black.withValues(alpha: 0.85),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) => DailyRewardPopup(nextReward: reward),
      transitionBuilder: (context, anim1, anim2, child) {
        return FadeTransition(
          opacity: anim1,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(
              CurvedAnimation(parent: anim1, curve: Curves.easeOut),
            ),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Container(
          width: MediaQuery.of(context).size.width * 0.94,
          constraints: const BoxConstraints(maxWidth: 480),
          child: AspectRatio(
            aspectRatio: 0.64, // Matches the raww1.png typical aspect ratio
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // The New Image (raww1.png)
                    Positioned.fill(
                      child: Image.asset(
                        'assets/images/raww1.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    
                    // Ultra-fast and sensitive Clickable Area for "Go Claim Now"
                    Positioned(
                      bottom: constraints.maxHeight * 0.08, // Adjusted for raww1.png button position
                      child: GestureDetector(
                        onTapDown: (_) => HapticFeedback.selectionClick(), // Instant feedback on touch down
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(context);
                          // Fast and smooth navigation
                          Navigator.push(
                            context,
                            PageRouteBuilder(
                              pageBuilder: (c, a1, a2) => const DailyRewardsPage(),
                              transitionsBuilder: (c, a1, a2, child) => 
                                FadeTransition(opacity: a1, child: child),
                              transitionDuration: const Duration(milliseconds: 200),
                            ),
                          );
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: constraints.maxWidth * 0.85,
                          height: constraints.maxHeight * 0.18, // Large hit area
                          color: Colors.transparent,
                        ),
                      ),
                    ),
                    
                    // Close detection for the rest of the area or a specific close point if needed
                    // Usually users click outside to close, but we can add a small close detector at the very bottom
                    Positioned(
                      bottom: 0,
                      child: GestureDetector(
                        onTap: () => Navigator.pop(context),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: constraints.maxWidth * 0.4,
                          height: constraints.maxHeight * 0.06,
                          color: Colors.transparent,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../royal_quest/theme/app_theme.dart';

class RoyalXoIntro extends StatefulWidget {
  final VoidCallback onIntroComplete;

  const RoyalXoIntro({super.key, required this.onIntroComplete});

  @override
  State<RoyalXoIntro> createState() => _RoyalXoIntroState();
}

class _RoyalXoIntroState extends State<RoyalXoIntro>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _currentImageIndex = 0;

  final List<String> _introImages = [
    'assets/games/royal_xo/intro1.png',
    'assets/games/royal_xo/intro2.png',
    'assets/games/royal_xo/intro3.png',
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _playIntroSequence();
  }

  Future<void> _playIntroSequence() async {
    for (int i = 0; i < _introImages.length; i++) {
      setState(() {
        _currentImageIndex = i;
      });
      await _controller.forward();
      await Future.delayed(const Duration(milliseconds: 500));
      _controller.reset();
    }

    // بعد انتهاء الصور، انتقل للعبة
    if (mounted) {
      widget.onIntroComplete();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.primaryNavy,
              AppTheme.primaryDark,
            ],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // شعار Royal XO
              Text(
                'Royal XO',
                style: TextStyle(
                  fontSize: 60,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.goldLight,
                  shadows: [
                    Shadow(
                      color: AppTheme.goldAccent,
                      blurRadius: 30,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 800.ms).scale(),
              
              const SizedBox(height: 40),
              
              // الصورة الحالية
              Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.goldAccent.withValues(alpha: 0.4),
                      blurRadius: 30,
                      spreadRadius: 10,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    _introImages[_currentImageIndex],
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      // إذا لم توجد الصور، عرض placeholder
                      return Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppTheme.secondaryNavy.withValues(alpha: 0.8),
                              AppTheme.secondaryNavy.withValues(alpha: 0.6),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Center(
                          child: Icon(
                            Icons.grid_3x3,
                            size: 100,
                            color: AppTheme.goldAccent,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ).animate(
                onPlay: (controller) => controller.forward(),
              ).scale(
                duration: 800.ms,
                curve: Curves.elasticOut,
              ),
              
              const SizedBox(height: 40),
              
              // مؤشر التقدم
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _introImages.length,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    height: 8,
                    width: _currentImageIndex == index ? 24 : 8,
                    decoration: BoxDecoration(
                      color: _currentImageIndex == index
                          ? AppTheme.goldLight
                          : AppTheme.goldAccent.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: _currentImageIndex == index
                          ? [
                              BoxShadow(
                                color: AppTheme.goldAccent.withValues(alpha: 0.5),
                                blurRadius: 8,
                              )
                            ]
                          : [],
                    ),
                  ),
                ),
              ),
              
              const SizedBox(height: 60),
              
              // نص التحميل
              Text(
                'جاري التحميل...',
                style: TextStyle(
                  fontSize: 18,
                  color: AppTheme.silverAccent,
                ),
              ).animate().fadeIn(delay: 500.ms, duration: 600.ms),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../royal_quest/theme/app_theme.dart';
import '../royal_quest/providers/game_provider.dart';
import 'royal_xo_provider.dart';
import 'royal_xo_game.dart';
import 'royal_xo_sound_service.dart';
import 'royal_xo_private_room_page.dart';
import '../../../widgets/web_banner_ad.dart';

class RoyalXoModeSelection extends StatefulWidget {
  const RoyalXoModeSelection({super.key});

  @override
  State<RoyalXoModeSelection> createState() => _RoyalXoModeSelectionState();
}

class _RoyalXoModeSelectionState extends State<RoyalXoModeSelection> {
  GameMode? _selectedMode;
  String? _selectedCurrency;
  int _amount = 10;
  final RoyalXoSoundService _soundService = RoyalXoSoundService();

  @override
  void initState() {
    super.initState();
    _soundService.playBackground();
  }

  @override
  void dispose() {
    _soundService.stopBackground();
    super.dispose();
  }

  Widget _buildMuteButton() {
    return GestureDetector(
      onTap: () {
        setState(() {
          _soundService.toggleMute();
        });
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.secondaryNavy.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppTheme.goldAccent.withValues(alpha: 0.5),
            width: 2,
          ),
        ),
        child: Icon(
          _soundService.isMuted ? Icons.volume_off : Icons.volume_up,
          color: AppTheme.goldLight,
          size: 24,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Background Image from the provided design
          Positioned.fill(
            child: Image.asset(
              'assets/images/games_bg.png',
              fit: BoxFit.fill,
              errorBuilder: (context, error, stackTrace) => Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppTheme.primaryNavy, AppTheme.primaryDark],
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  children: [
                    // Currency Bar at the top
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(child: _buildCurrencyBar(context)),
                          const SizedBox(width: 12),
                          _buildMuteButton(),
                        ],
                      ),
                    ),
                    
                    // Main Content Area
                    Expanded(
                      child: _selectedMode == null
                          ? _buildMainSelection(constraints)
                          : Center(
                              child: SingleChildScrollView(
                                child: _buildEntryPointsSelection(constraints),
                              ),
                            ),
                    ),
                    
                    // Back Button
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white, size: 32),
                      ),
                    ),
                  ],
                );
              }
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainSelection(BoxConstraints constraints) {
    return Stack(
      children: [
        // Single Player Button area
        Positioned(
          top: constraints.maxHeight * 0.53,
          left: constraints.maxWidth * 0.1,
          right: constraints.maxWidth * 0.1,
          child: GestureDetector(
            onTap: () {
              _soundService.playClick();
              setState(() {
                _selectedMode = GameMode.singlePlayer;
                _selectedCurrency = 'points';
                _amount = 10;
              });
            },
            child: Container(
              height: 75,
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: Colors.transparent, width: 0),
                boxShadow: const [],
              ),
              child: const Center(
                child: Icon(
                  Icons.person_rounded,
                  color: Colors.white,
                  size: 34,
                  shadows: [Shadow(color: AppTheme.goldAccent, blurRadius: 10)],
                ),
              ),
            ),
          ),
        ),

        // Multiplayer Button area
        Positioned(
          top: constraints.maxHeight * 0.68,
          left: constraints.maxWidth * 0.1,
          right: constraints.maxWidth * 0.1,
          child: GestureDetector(
            onTap: () {
              _soundService.playClick();
              setState(() {
                _selectedMode = GameMode.online;
                _selectedCurrency = null;
                _amount = 25;
              });
            },
            child: Container(
              height: 75,
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: Colors.transparent, width: 0),
                boxShadow: const [],
              ),
              child: const Center(
                child: Icon(
                  Icons.people_alt_rounded,
                  color: Colors.white,
                  size: 34,
                  shadows: [Shadow(color: AppTheme.goldAccent, blurRadius: 10)],
                ),
              ),
            ),
          ),
        ),
      ],
    ).animate().fadeIn(duration: 800.ms);
  }

  Widget _buildEntryPointsSelection(BoxConstraints constraints) {
    return Container(
      width: constraints.maxWidth * 0.9,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.secondaryNavy.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.goldAccent, width: 2),
        boxShadow: [
          BoxShadow(color: AppTheme.goldAccent.withValues(alpha: 0.3), blurRadius: 20),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    _selectedMode == GameMode.singlePlayer ? 'مبارزة ملكية (AI)' : 'تحدي عالمي (أونلاين)',
                    style: const TextStyle(color: AppTheme.goldLight, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _selectedMode = null),
                  icon: const Icon(Icons.close, color: AppTheme.goldLight),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            if (_selectedMode == GameMode.online) ...[
              _buildMatchmakingButton(),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _buildOnlineOption('غرفة خاصة', Icons.star, true)),
                  const SizedBox(width: 8),
                  Expanded(child: _buildOnlineOption('انضمام برمز', Icons.vpn_key, false)),
                ],
              ),
              const SizedBox(height: 16),
            ],

            const Text('اختر نقاط الدخول وهدية الفوز', style: TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 12),
            
            Row(
              children: [
                Expanded(child: _buildCurrencyButton('points', '🍎', 'نقاط')),
                const SizedBox(width: 8),
                Expanded(child: _buildCurrencyButton('stars', '🪙', 'نجوم')),
              ],
            ),
            
            const SizedBox(height: 16),
            
            if (_selectedCurrency != null) ...[
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'نقاط الدخول: $_amount ${_selectedCurrency == 'points' ? '🍎' : '🪙'}',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              Slider(
                value: _amount.toDouble(),
                min: _selectedCurrency == 'points' ? 5 : 10,
                max: _selectedCurrency == 'points' ? 100 : 1000,
                activeColor: AppTheme.goldAccent,
                onChanged: (v) => setState(() => _amount = v.toInt()),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _startGame(isMatchmaking: _isMatchmakingSelected),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.goldAccent,
                  foregroundColor: Colors.black,
                  minimumSize: const Size(double.infinity, 55),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                child: Text(
                  _selectedMode == GameMode.singlePlayer ? 'ابدأ التدريب الملكي' : 'ابدأ المعركة العالمية',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ],
        ),
      ),
    ).animate().scale(duration: 400.ms, curve: Curves.easeOut);
  }

  bool _isMatchmakingSelected = false;

  Widget _buildMatchmakingButton() {
    return GestureDetector(
      onTap: () {
        _soundService.playClick();
        setState(() {
          _isMatchmakingSelected = true;
          _selectedCurrency ??= 'points'; // تعيين افتراضي إذا لم يتم الاختيار
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppTheme.goldAccent, AppTheme.goldLight],
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppTheme.goldAccent.withValues(alpha: 0.4),
              blurRadius: 15,
              spreadRadius: 2,
            ),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.flash_on, color: AppTheme.primaryDark, size: 24),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'بحث سريع عن خصم (عالمي)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryDark,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOnlineOption(String title, IconData icon, bool isCreate) {
    return GestureDetector(
      onTap: () {
        _soundService.playClick();
        if (isCreate) {
          // Navigate to Private Room Page
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MultiProvider(
                providers: [
                  ChangeNotifierProvider(
                    create: (_) => RoyalXoProvider(
                      mode: GameMode.online,
                      currency: _selectedCurrency ?? 'points',
                      entryCost: _amount,
                      rewardAmount: (_amount * 1.5).toInt(),
                    ),
                  ),
                  ChangeNotifierProvider(create: (_) => GameProvider()),
                ],
                child: RoyalXoPrivateRoomPage(
                  currency: _selectedCurrency ?? 'points',
                  entryCost: _amount,
                  rewardAmount: (_amount * 1.5).toInt(),
                ),
              ),
            ),
          );
        } else {
          _showJoinRoomDialog();
        }
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppTheme.secondaryNavy.withValues(alpha: 0.8),
              AppTheme.secondaryNavy.withValues(alpha: 0.6),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppTheme.goldAccent.withValues(alpha: 0.5),
            width: 2,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 32,
              color: AppTheme.goldLight,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.goldLight,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _showJoinRoomDialog() {
    final roomController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.primaryNavy,
        title: const Text(
          'أدخل رمز الغرفة',
          style: TextStyle(color: AppTheme.goldLight),
        ),
        content: TextField(
          controller: roomController,
          style: const TextStyle(color: AppTheme.textWhite),
          decoration: InputDecoration(
            hintText: 'رمز الغرفة',
            hintStyle: const TextStyle(color: AppTheme.silverAccent),
            filled: true,
            fillColor: AppTheme.secondaryNavy.withValues(alpha: 0.5),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _soundService.playClick();
              Navigator.pop(context);
            },
            child: const Text(
              'إلغاء',
              style: TextStyle(color: AppTheme.silverAccent),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              _soundService.playClick();
              final roomId = roomController.text.trim();
              if (roomId.isNotEmpty) {
                Navigator.pop(context);
                _joinOnlineRoom(roomId);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.goldAccent,
            ),
            child: const Text(
              'انضمام',
              style: TextStyle(color: AppTheme.primaryDark),
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildCurrencyButton(String currency, String icon, String label) {
    final isSelected = _selectedCurrency == currency;
    
    return GestureDetector(
      onTap: () {
        _soundService.playClick();
        if (currency == 'points') {
          _soundService.playGems();
        } else {
          _soundService.playCoins();
        }
        setState(() {
          _selectedCurrency = currency;
          _amount = currency == 'points' ? 10 : 20;
        });
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isSelected
                ? [
                    AppTheme.goldAccent.withValues(alpha: 0.3),
                    AppTheme.goldAccent.withValues(alpha: 0.1),
                  ]
                : [
                    AppTheme.secondaryNavy.withValues(alpha: 0.8),
                    AppTheme.secondaryNavy.withValues(alpha: 0.6),
                  ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppTheme.goldAccent : AppTheme.goldAccent.withValues(alpha: 0.3),
            width: isSelected ? 3 : 2,
          ),
        ),
        child: Column(
          children: [
            Text(
              icon,
              style: const TextStyle(fontSize: 40),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isSelected ? AppTheme.goldLight : AppTheme.silverAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrencyBar(BuildContext context) {
    return Consumer<GameProvider>(
      builder: (context, walletProvider, child) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.secondaryNavy.withValues(alpha: 0.9),
                AppTheme.secondaryNavy.withValues(alpha: 0.7),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppTheme.goldAccent.withValues(alpha: 0.5),
              width: 2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildCurrencyItem(
                '🍎',
                walletProvider.state.playerBalance.points.toString(),
                'نقاط',
              ),
              Container(
                width: 1,
                height: 20,
                color: AppTheme.goldAccent.withValues(alpha: 0.3),
              ),
              _buildCurrencyItem(
                '🪙',
                walletProvider.state.playerBalance.stars.toString(),
                'نجوم',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCurrencyItem(String icon, String value, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          icon,
          style: const TextStyle(fontSize: 18),
        ),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.goldLight,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                color: AppTheme.silverAccent,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _startGame({bool isMatchmaking = false, String? joinRoomId}) async {
    if (_selectedMode == null || (_selectedCurrency == null && joinRoomId == null)) return;
    
    final walletProvider = Provider.of<GameProvider>(context, listen: false);
    final reward = (_amount * 1.5).toInt();
    
    if (joinRoomId == null) {
      final balance = _selectedCurrency == 'points' 
          ? walletProvider.state.playerBalance.points 
          : walletProvider.state.playerBalance.stars;
          
      if (balance < _amount) {
        _showError('لا تملك ${_selectedCurrency == 'points' ? 'نقاط' : 'نجوم'} كافية!');
        return;
      }
      
      final success = await walletProvider.deductCurrency(_selectedCurrency!, _amount);
      if (!success) {
        _showError('فشل خصم المبلغ!');
        return;
      }

      // Show Web Banner Ad on web after deducting currency
      if (kIsWeb && mounted) {
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) {
            showWebBannerAdDialog(context);
          }
        });
      }
    }
    
    if (context.mounted) {
      final user = FirebaseAuth.instance.currentUser;
      final myName = user?.displayName ?? 'أنت';
      final myPhoto = user?.photoURL; // Corrected to .photoURL

      // Logic for Single Player vs Online
      if (_selectedMode == GameMode.singlePlayer) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => RoyalXoGame(
              mode: GameMode.singlePlayer,
              currency: _selectedCurrency!,
              entryCost: _amount,
              rewardAmount: reward,
              playerXName: myName,
              playerXPhoto: myPhoto,
              playerOName: 'الجهاز الملكي (AI)',
              playerOPhoto: 'https://firebasestorage.googleapis.com/v0/b/royaldoor86-e6489.appspot.com/o/assets%2Frobot_avatar.png?alt=media',
            ),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => RoyalXoGame(
              mode: GameMode.online,
              currency: _selectedCurrency ?? 'points',
              entryCost: _amount,
              rewardAmount: reward,
              autoStartMatchmaking: isMatchmaking || (joinRoomId == null && !_isMatchmakingSelected),
              joinRoomId: joinRoomId,
              playerXName: myName,
              playerXPhoto: myPhoto,
            ),
          ),
        );
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _joinOnlineRoom(String roomId) {
    setState(() {
      _selectedMode = GameMode.online;
    });
    _startGame(joinRoomId: roomId);
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'royal_xo_provider.dart';
import 'royal_xo_screen.dart';
import 'royal_xo_mode_selection.dart';
import '../royal_quest/providers/game_provider.dart';

class RoyalXoGame extends StatelessWidget {
  final GameMode mode;
  final String currency;
  final int entryCost;
  final int rewardAmount;
  final bool autoStartMatchmaking;
  final String? joinRoomId;
  final String? playerXName;
  final String? playerOName;
  final String? playerXPhoto;
  final String? playerOPhoto;

  const RoyalXoGame({
    super.key,
    required this.mode,
    required this.currency,
    required this.entryCost,
    required this.rewardAmount,
    this.autoStartMatchmaking = false,
    this.joinRoomId,
    this.playerXName,
    this.playerOName,
    this.playerXPhoto,
    this.playerOPhoto,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final p = RoyalXoProvider(
              mode: mode,
              currency: currency,
              entryCost: entryCost,
              rewardAmount: rewardAmount,
              autoStartMatchmaking: autoStartMatchmaking,
              joinRoomId: joinRoomId,
            );
            if (playerXName != null || playerOName != null) {
              p.startGame(
                mode,
                playerXName: playerXName,
                playerOName: playerOName,
                playerXPhoto: playerXPhoto,
                playerOPhoto: playerOPhoto,
              );
            }
            return p;
          },
        ),
        ChangeNotifierProvider(
          create: (_) => GameProvider(),
        ),
      ],
      child: const RoyalXoScreen(),
    );
  }
}

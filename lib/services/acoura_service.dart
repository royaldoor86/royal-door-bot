import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

class AcouraService {
  static const String baseUrl = 'https://api.acoura.com';
  static String? _accessToken;

  static String? get accessToken => _accessToken;
  static bool get isTokenConfigured => (_accessToken ?? '').trim().isNotEmpty;

  static void setAccessToken(String token) {
    _accessToken = token.trim().isEmpty ? null : token.trim();
  }

  static Future<void> requestMicrophonePermission() async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      return;
    }
  }

  static Future<void> handleUnityMessage(String rawMessage) async {
    try {
      final decoded = jsonDecode(rawMessage);
      if (decoded is! Map<String, dynamic>) {
        return;
      }

      final rawType = decoded['type'] ?? decoded['action'];
      final type = rawType?.toString();
      if (type == null || type.isEmpty) {
        return;
      }

      switch (type) {
        case 'PlayerMicStateChanged':
          await handlePlayerMicStateChange(decoded['isMicOpen'] == true);
          break;
        case 'OpponentMicStateChanged':
          await handleOpponentMicStateChange(decoded['isMicOpen'] == true);
          break;
        case 'EntryPointsRequested':
        case 'PlayerWon':
        case 'PlayerLost':
        case 'EntryPointsRefundRequested':
          break;
      }
    } catch (_) {
      // ignore malformed Unity payloads.
    }
  }

  static Future<void> handlePlayerMicStateChange(bool isMicOpen) async {
    await requestMicrophonePermission();
    await sendPlayerMicStateToAcoura(isMicOpen);
  }

  static Future<void> handleOpponentMicStateChange(bool isMicOpen) async {
    await sendOpponentMicStateToAcoura(isMicOpen);
  }

  static Future<void> syncMicStateOnStartup() async {
    final playerMicState = await getPlayerMicStateFromAcoura();
    if (playerMicState != null) {
      await handlePlayerMicStateChange(playerMicState);
    }

    final opponentMicState = await getOpponentMicStateFromAcoura();
    if (opponentMicState != null) {
      await handleOpponentMicStateChange(opponentMicState);
    }
  }

  static Future<void> sendPlayerMicStateToAcoura(bool isMicOpen) async {
    if (!isTokenConfigured) return;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/microphone/player/state'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_accessToken',
        },
        body: jsonEncode({
          'microphoneEnabled': isMicOpen,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return;
      }
    } catch (_) {
      // Ignore network issues and continue gracefully.
    }
  }

  static Future<void> sendOpponentMicStateToAcoura(bool isMicOpen) async {
    if (!isTokenConfigured) return;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/microphone/opponent/state'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_accessToken',
        },
        body: jsonEncode({
          'audioEnabled': isMicOpen,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return;
      }
    } catch (_) {
      // Ignore network issues and continue gracefully.
    }
  }

  static Future<bool?> getPlayerMicStateFromAcoura() async {
    if (!isTokenConfigured) return null;

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/microphone/player/state'),
        headers: {'Authorization': 'Bearer $_accessToken'},
      );

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);
      if (data is Map) {
        final value = data['microphoneEnabled'];
        if (value is bool) {
          return value;
        }
      }
    } catch (_) {
      // Ignore network errors and return null.
    }

    return null;
  }

  static Future<bool?> getOpponentMicStateFromAcoura() async {
    if (!isTokenConfigured) return null;

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/microphone/opponent/state'),
        headers: {'Authorization': 'Bearer $_accessToken'},
      );

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);
      if (data is Map) {
        final value = data['audioEnabled'];
        if (value is bool) {
          return value;
        }
      }
    } catch (_) {
      // Ignore network errors and return null.
    }

    return null;
  }
}

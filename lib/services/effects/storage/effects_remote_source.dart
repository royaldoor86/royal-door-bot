// lib/services/effects/storage/effects_remote_source.dart
import 'package:firebase_storage/firebase_storage.dart';

class EffectsRemoteSource {
  EffectsRemoteSource._();
  static final EffectsRemoteSource instance = EffectsRemoteSource._();
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Future<String> downloadUrl(String path) async {
    try {
      return await _storage.ref(path).getDownloadURL();
    } catch (_) {
      return '';
    }
  }
}

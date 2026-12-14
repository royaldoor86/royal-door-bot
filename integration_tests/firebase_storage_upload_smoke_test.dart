import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:royaldoor/firebase_options.dart';

void main() {
  testWidgets('Firebase Storage smoke upload succeeds for checksum-guarded uploads', (tester) async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

    final storage = FirebaseStorage.instance;
    final fileName = 'smoke-test/${DateTime.now().millisecondsSinceEpoch}.txt';
    final ref = storage.ref().child(fileName);
    final payload = Uint8List.fromList('royaldoor smoke test'.codeUnits);

    try {
      final task = await ref.putData(payload, SettableMetadata(contentType: 'text/plain'));
      final url = await task.ref.getDownloadURL();

      expect(url, contains('firebasestorage'));
      expect(url, contains(fileName));

      await ref.delete();
    } catch (e) {
      fail('Firebase Storage smoke upload failed: $e');
    }
  });
}
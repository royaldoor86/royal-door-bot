import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// This file is used to get the Facebook Key Hash for debugging
/// Add this function call temporarily in your main.dart or run it as a debug page
void printFacebookKeyHash() async {
  try {
    const platform = MethodChannel('com.royaldoor.facebook');
    final String keyHash = await platform.invokeMethod('getKeyHash');
    debugPrint('═══════════════════════════════════════');
    debugPrint('FACEBOOK KEY HASH: $keyHash');
    debugPrint('═══════════════════════════════════════');
    debugPrint('');
    debugPrint('Add this Key Hash to your Facebook Developer Console:');
    debugPrint('https://developers.facebook.com/apps/');
    debugPrint('');
    debugPrint('Go to: Settings > Basic > Key Hashes');
    debugPrint('Paste the key hash above and save changes');
    debugPrint('═══════════════════════════════════════');
  } catch (e) {
    debugPrint('Error getting key hash: $e');
  }
}

/// Debug page to display the Facebook Key Hash
class FacebookKeyHashDebugPage extends StatefulWidget {
  const FacebookKeyHashDebugPage({super.key});

  @override
  State<FacebookKeyHashDebugPage> createState() => _FacebookKeyHashDebugPageState();
}

class _FacebookKeyHashDebugPageState extends State<FacebookKeyHashDebugPage> {
  String? keyHash;
  bool isLoading = false;
  String? error;

  Future<void> getKeyHash() async {
    setState(() {
      isLoading = true;
      error = null;
      keyHash = null;
    });

    try {
      const platform = MethodChannel('com.royaldoor.facebook');
      final String hash = await platform.invokeMethod('getKeyHash');
      setState(() {
        keyHash = hash;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Facebook Key Hash Debug'),
        backgroundColor: const Color(0xFF0F172A),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                const CircularProgressIndicator()
              else if (error != null)
                Column(
                  children: [
                    const Icon(Icons.error, color: Colors.red, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      'Error: $error',
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                )
              else if (keyHash != null)
                Column(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      'Facebook Key Hash:',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey[800],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        keyHash!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 16,
                          color: Colors.green,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Add this Key Hash to your Facebook Developer Console:',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'https://developers.facebook.com/apps/\nGo to: Settings > Basic > Key Hashes',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.blue),
                    ),
                  ],
                )
              else
                const Text('Press the button to get the Key Hash'),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: isLoading ? null : getKeyHash,
                child: const Text('Get Facebook Key Hash'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

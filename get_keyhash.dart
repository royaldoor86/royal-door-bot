// Add this to your main.dart temporarily to get the Facebook Key Hash
// Run the app and check the console output

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void getFacebookKeyHash() async {
  try {
    // This will print the key hash in the console
    // Only works on Android
    const platform = MethodChannel('com.royaldoor.live/facebook');
    final String keyHash = await platform.invokeMethod('getKeyHash');
    print('Facebook Key Hash: $keyHash');
  } catch (e) {
    print('Error getting key hash: $e');
  }
}

// Add this to your MainActivity.kt (android/app/src/main/kotlin/com/royaldoor/live/MainActivity.kt)
/*
class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.royaldoor.live/facebook").setMethodCallHandler {
            call, result ->
            if (call.method == "getKeyHash") {
                try {
                    val packageInfo = packageManager.getPackageInfo(
                        packageName,
                        PackageManager.GET_SIGNATURES
                    )
                    for (signature in packageInfo.signatures) {
                        val md = MessageDigest.getInstance("SHA-1")
                        md.update(signature.toByteArray())
                        val keyHash = Base64.encodeToString(md.digest(), Base64.DEFAULT)
                        result.success(keyHash.trim())
                        return@setMethodCallHandler
                    }
                    result.error("UNAVAILABLE", "Key hash not found", null)
                } catch (e: Exception) {
                    result.error("ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
*/

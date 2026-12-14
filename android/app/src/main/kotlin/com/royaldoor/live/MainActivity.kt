package com.royaldoor.live

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin
import com.royaldoor.live.ListTileNativeAdFactory
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.util.Base64
import java.security.MessageDigest
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Bundle
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat

class MainActivity : FlutterActivity() {
    private val UNITY_CHANNEL = "com.royaldoor.unity"
    private val FACEBOOK_CHANNEL = "com.royaldoor.facebook"
    private var currentGemsBalance: Int = 0
    private var unityIntent: Intent? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        activeMainActivity = java.lang.ref.WeakReference(this)

        // Enable Edge-to-Edge display for Android 15+ compatibility
        enableEdgeToEdge()

        // تهيئة PlayerPrefs لـ Unity لضمان عمل Firebase في اللعبة
        try {
            val prefs = getSharedPreferences("${packageName}.v2.playerprefs", MODE_PRIVATE)
            prefs.edit().apply {
                putString("FirebaseDatabaseUrl", "https://royaldoor86-e6489-default-rtdb.firebaseio.com")
                apply()
            }
            android.util.Log.d("UnityBridge", "FirebaseDatabaseUrl set in PlayerPrefs")
        } catch (e: Exception) {
            android.util.Log.e("UnityBridge", "Error setting PlayerPrefs: ${e.message}")
        }
    }

    // Enable Edge-to-Edge display support for Android 15+
    private fun enableEdgeToEdge() {
        WindowCompat.setDecorFitsSystemWindows(window, false)

        val controller = WindowInsetsControllerCompat(window, window.decorView)
        controller.show(WindowInsetsCompat.Type.statusBars())
        controller.show(WindowInsetsCompat.Type.navigationBars())
        controller.isAppearanceLightStatusBars = true
        controller.isAppearanceLightNavigationBars = true

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.statusBarColor = android.graphics.Color.TRANSPARENT
            window.navigationBarColor = android.graphics.Color.TRANSPARENT
        }
    }

    // Store player data for Unity to read
    fun setUnityPlayerData(
        name: String,
        photoUrl: String,
        points: Int,
        gameId: String,
        entryCost: Int,
        winReward: Int
    ) {
        try {
            val prefs = getSharedPreferences("${packageName}.v2.playerprefs", MODE_PRIVATE)
            prefs.edit().apply {
                putString("playerName", name)
                putString("playerPhotoUrl", photoUrl)
                putInt("playerPoints", points)
                putInt("PlayerScore", points)
                putString("gameId", gameId)
                putInt("entryFee", entryCost)
                putInt("entryCost", entryCost)
                putInt("winReward", winReward)
                apply()
            }
            android.util.Log.d("UnityBridge", "Player data set in PlayerPrefs - Points: $points, Name: $name, EntryFee: 10")
        } catch (e: Exception) {
            android.util.Log.e("UnityBridge", "Error setting player data: ${e.message}")
        }
    }

    // Called by Unity to deduct points from Flutter
    fun deductPointsFromUnity(amount: Int): Boolean {
        try {
            val currentPoints = currentGemsBalance
            if (currentPoints < amount) {
                android.util.Log.d("UnityBridge", "Insufficient points: $currentPoints < $amount")
                return false
            }
            
            currentGemsBalance -= amount
            
            // Save new balance to PlayerPrefs
            val prefs = getSharedPreferences("${packageName}.v2.playerprefs", MODE_PRIVATE)
            prefs.edit().apply {
                putInt("playerPoints", currentGemsBalance)
                apply()
            }
            
            android.util.Log.d("UnityBridge", "Points deducted: $amount, New balance: $currentGemsBalance")
            return true
        } catch (e: Exception) {
            android.util.Log.e("UnityBridge", "Error deducting points: ${e.message}")
            return false
        }
    }

    // Called by Unity to update points after game
    fun updatePointsFromUnity(newBalance: Int) {
        try {
            currentGemsBalance = newBalance
            
            // Save to PlayerPrefs
            val prefs = getSharedPreferences("${packageName}.v2.playerprefs", MODE_PRIVATE)
            prefs.edit().apply {
                putInt("playerPoints", newBalance)
                apply()
            }
            
            android.util.Log.d("UnityBridge", "Points updated from Unity: $newBalance")
        } catch (e: Exception) {
            android.util.Log.e("UnityBridge", "Error updating points: ${e.message}")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        GoogleMobileAdsPlugin.registerNativeAdFactory(
            flutterEngine,
            "listTile",
            ListTileNativeAdFactory(this)
        )

        // التواصل مع Unity
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UNITY_CHANNEL)
        unityMethodChannel = methodChannel
        MainActivity.setUnityMethodChannel(methodChannel) // Set the channel for Unity to use
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "sendUnityMessage" -> {
                    val target = call.argument<String>("target") ?: "GameManager"
                    val method = call.argument<String>("method")
                    val message = call.argument<String>("message")
                    if (method.isNullOrBlank() || message == null) {
                        result.error("INVALID_ARGUMENT", "Unity message is incomplete", null)
                    } else {
                        result.success(sendUnityMessage(target, method, message))
                    }
                }
                "setGemsBalance" -> {
                    val balance = call.argument<Int>("balance") ?: 0
                    val target = call.argument<String>("target") ?: "GameManager"
                    currentGemsBalance = balance
                    
                    // إرسال الرصيد إلى Unity
                    try {
                        val unityPlayerClass = Class.forName("com.unity3d.player.UnityPlayer")
                        val sendMessageMethod = unityPlayerClass.getMethod(
                            "UnitySendMessage",
                            String::class.java, String::class.java, String::class.java
                        )
                        sendMessageMethod.invoke(null, target, "SetGemsBalance", balance.toString())
                        android.util.Log.d("UnityChannel", "Points balance sent to Unity object [$target]: $balance")
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("UnityChannel", "Error sending to Unity object [$target]: ${e.message}")
                        result.success(false)
                    }
                }
                "requestAppBalance" -> {
                    // Unity تطلب الرصيد من التطبيق
                    result.success(currentGemsBalance)
                }
                "deductPoints" -> {
                    // Unity تطلب خصم النقاط
                    val amount = call.argument<Int>("amount") ?: 0
                    val success = deductPointsFromUnity(amount)
                    result.success(success)
                }
                "updatePoints" -> {
                    // Unity تحديث الرصيد بعد اللعبة
                    val newBalance = call.argument<Int>("balance") ?: currentGemsBalance
                    updatePointsFromUnity(newBalance)
                    result.success(true)
                }
                "openUnityGame" -> {
                    try {
                        val gameName = call.argument<String>("gameName") ?: "Royal Snake"
                        val playerName = call.argument<String>("playerName") ?: "اللاعب"
                        val playerPhotoUrl = call.argument<String>("playerPhotoUrl") ?: ""
                        val playerPoints = call.argument<Int>("playerPoints") ?: 0
                        val gameId = call.argument<String>("gameId") ?: "royal_snake"
                        val userDataJson = call.argument<String>("userDataJson")

                        // حفظ الرصيد الحالي
                        currentGemsBalance = playerPoints

                        // حفظ البيانات في PlayerPrefs لـ Unity
                        val entryCost = call.argument<Int>("entryCost") ?: 100
                        val winReward = call.argument<Int>("winReward") ?: 200
                        setUnityPlayerData(
                            playerName,
                            playerPhotoUrl,
                            playerPoints,
                            gameId,
                            entryCost,
                            winReward
                        )

                        // تعيين FirebaseDatabaseUrl في PlayerPrefs
                        try {
                            val prefs = getSharedPreferences("${packageName}.v2.playerprefs", MODE_PRIVATE)
                            prefs.edit().apply {
                                putString("FirebaseDatabaseUrl", "https://royaldoor86-e6489-default-rtdb.firebaseio.com")
                                putString("FirebaseAppId", "1:836724893984:android:102b64a39876193e990f45")
                                apply()
                            }
                            android.util.Log.d("UnityBridge", "Firebase config set in PlayerPrefs")
                        } catch (e: Exception) {
                            android.util.Log.e("UnityBridge", "Error setting Firebase config: ${e.message}")
                        }

                        try {
                            val intent = Intent(this, Class.forName("com.unity3d.player.UnityPlayerActivity"))
                            intent.putExtra("gameName", gameName)
                            intent.putExtra("playerName", playerName)
                            intent.putExtra("playerPhotoUrl", playerPhotoUrl)
                            intent.putExtra("playerPoints", playerPoints)
                            intent.putExtra("gameId", gameId)

                            unityIntent = intent
                            startActivityForResult(intent, 1001)
                        } catch (e: ClassNotFoundException) {
                            result.error("UNITY_DISABLED", "Unity library is temporarily disabled", null)
                        }
                        if (!userDataJson.isNullOrBlank()) {
                            mainHandler.postDelayed({
                                val startMenuSent = sendUnityMessage("StartMenu", "SetUserDataFromFlutter", userDataJson)
                                val playerInfoSent = sendUnityMessage("PlayerInfoManager", "SetUserDataFromFlutter", userDataJson)
                                android.util.Log.d(
                                    "UnityChannel",
                                    "Fallback user data sent: StartMenu=$startMenuSent, PlayerInfoManager=$playerInfoSent"
                                )
                            }, 3000)
                        }
                        android.util.Log.d("UnityChannel", "Opened Unity Activity for [$gameId] with points: $playerPoints")
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("UnityChannel", "Failed to open Unity activity: ${e.message}")
                        result.error("OPEN_UNITY_FAILED", e.message, null)
                    }
                }
                "closeUnityGame" -> {
                    try {
                        restoreMainActivity("closeUnityGame")
                        finishActivity(1001)
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("UnityChannel", "Failed to close Unity activity: ${e.message}")
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Facebook Key Hash Channel
        val facebookChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FACEBOOK_CHANNEL)
        facebookChannel.setMethodCallHandler { call, result ->
            if (call.method == "getKeyHash") {
                try {
                    val signatures: Array<Signature>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        val packageInfo = packageManager.getPackageInfo(
                            packageName,
                            PackageManager.GET_SIGNING_CERTIFICATES
                        )
                        packageInfo.signingInfo?.apkContentsSigners
                    } else {
                        @Suppress("DEPRECATION")
                        val packageInfo = packageManager.getPackageInfo(
                            packageName,
                            PackageManager.GET_SIGNATURES
                        )
                        @Suppress("DEPRECATION")
                        packageInfo.signatures
                    }

                    if (signatures != null && signatures.isNotEmpty()) {
                        for (signature in signatures) {
                            val md = MessageDigest.getInstance("SHA-1")
                            md.update(signature.toByteArray())
                            val keyHash = Base64.encodeToString(md.digest(), Base64.DEFAULT)
                            android.util.Log.d("FacebookKeyHash", "Key Hash: $keyHash")
                            result.success(keyHash.trim())
                            return@setMethodCallHandler
                        }
                    }
                    result.error("UNAVAILABLE", "Key hash not found", null)
                } catch (e: Exception) {
                    android.util.Log.e("FacebookKeyHash", "Error getting key hash: ${e.message}")
                    result.error("ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 1001) {
            android.util.Log.d("UnityChannel", "Unity Activity closed with result: $resultCode")
            unityIntent = null
            restoreMainActivity("Unity Activity result")

            mainHandler.post {
                try {
                    if (unityExitMessageReceived) {
                        android.util.Log.d("UnityChannel", "Skipping duplicate Unity exit notification")
                    } else {
                        _unityMethodChannel?.invokeMethod(
                            "onUnityMessage",
                            "{\"type\":\"close_unity\",\"activityClosed\":true}"
                        )
                    }
                    unityExitMessageReceived = false
                } catch (e: Exception) {
                    android.util.Log.e("UnityChannel", "Error notifying Flutter: ${e.message}")
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        unityMethodChannel = null
        try {
            GoogleMobileAdsPlugin.unregisterNativeAdFactory(flutterEngine, "listTile")
        } catch (e: Exception) {
            // Plugin might not be registered, ignore error
        }
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun sendUnityMessage(target: String, method: String, message: String): Boolean {
        return try {
            val unityPlayerClass = Class.forName("com.unity3d.player.UnityPlayer")
            val sendMessageMethod = unityPlayerClass.getMethod(
                "UnitySendMessage",
                String::class.java, String::class.java, String::class.java
            )
            sendMessageMethod.invoke(null, target, method, message)
            android.util.Log.d("UnityChannel", "UnitySendMessage invoked: $target.$method")
            true
        } catch (e: Exception) {
            android.util.Log.e("UnityChannel", "UnitySendMessage failed: ${e.message}")
            false
        }
    }

    private fun restoreMainActivity(reason: String) {
        android.util.Log.d("UnityChannel", "Restoring MainActivity: $reason")
        val restoreIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        startActivity(restoreIntent)
        try {
            val activityManager = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
            activityManager.moveTaskToFront(taskId, 0)
        } catch (e: Exception) {
            android.util.Log.w("UnityChannel", "Could not move task to front: ${e.message}")
        }
    }

    companion object {
        private var _unityMethodChannel: MethodChannel? = null
        private val mainHandler = Handler(Looper.getMainLooper())
        private var activeMainActivity: java.lang.ref.WeakReference<MainActivity>? = null
        @Volatile private var unityExitMessageReceived = false

        fun setUnityMethodChannel(channel: MethodChannel) {
            _unityMethodChannel = channel
        }

        // هذه الدالة تستدعى من Unity عبر FlutterMessageBridge
        @JvmStatic
        fun sendUnityMessageToFlutter(message: String) {
            android.util.Log.d("UnityBridge", "Received message from Unity: $message")
            mainHandler.post {
                val activity = activeMainActivity?.get()
                if (activity != null && (
                        message.contains("BackToGamesRequested") ||
                        message.contains("close_unity") ||
                        message.contains("exitGame")
                    )) {
                    unityExitMessageReceived = true
                    activity.restoreMainActivity("Unity exit message")
                }
                val channel = _unityMethodChannel
                if (channel == null) {
                    android.util.Log.e("UnityBridge", "Flutter MethodChannel is not attached; dropped Unity message")
                } else {
                    channel.invokeMethod("onUnityMessage", message)
                }
            }
        }
    }

    private var unityMethodChannel: MethodChannel? = null
}

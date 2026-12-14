using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.UI;

/// <summary>
/// جسر موحد بين Flutter و Unity لإدارة الألعاب المتعددة ونظام النقاط
/// Attach this script to a persistent GameObject in Unity named "PlayerInfoManager" or "GameManager"
/// </summary>
public class UnityMultiGameBridge : MonoBehaviour
{
    private static UnityMultiGameBridge _instance;
    public static UnityMultiGameBridge Instance => _instance;

    [Header("بيانات اللاعب الحالية")]
    public string playerName = "اللاعب";
    public string profilePicUrl = "";
    public int currentPoints = 0;
    public int entryCost = 100;
    public int winReward = 200;

    [Header("بيانات اللعبة الحالية")]
    public string gameId = "royal_snake";
    public string gameName = "Royal Snake";
    public string bundlePath = "";
    public string sceneName = "";
    public List<FlutterFriendData> friends = new List<FlutterFriendData>();

    [Header("عناصر الواجهة (اختياري)")]
    public Text nameText;
    public Text pointsText;
    public Text entryCostText;
    public Text winRewardText;

    private void Awake()
    {
        if (_instance != null && _instance != this)
        {
            Destroy(gameObject);
            return;
        }
        _instance = this;
        DontDestroyOnLoad(gameObject);

        // قراءة البيانات الابتدائية من PlayerPrefs إن وجدت
        LoadFromPlayerPrefs();
    }

    private void Start()
    {
        // إعلام Flutter أن Unity جاهزة للاستلام
        SendToFlutter("{\"action\":\"UnityReady\"}");
    }

    /// <summary>
    /// يتم استدعاؤها مباشرة من Flutter عند فتح أي لعبة
    /// Target: "PlayerInfoManager", Method: "SetUserDataFromFlutter"
    /// </summary>
    public void SetUserDataFromFlutter(string jsonMessage)
    {
        try
        {
            Debug.Log($"UnityMultiGameBridge: Received payload from Flutter: {jsonMessage}");
            var payload = JsonUtility.FromJson<UserDataPayload>(jsonMessage);

            if (payload != null)
            {
                // حفظ userId إذا كان موجوداً
                if (!string.IsNullOrEmpty(payload.userId))
                {
                    PlayerPrefs.SetString("currentUserId", payload.userId);
                    Debug.Log($"UnityMultiGameBridge: Saved userId to PlayerPrefs: {payload.userId}");
                }

                playerName = string.IsNullOrEmpty(payload.name) ? "اللاعب" : payload.name;
                // Use profilePic as the primary field from Firestore
                profilePicUrl = !string.IsNullOrEmpty(payload.profilePic) ? payload.profilePic : "";
                currentPoints = Mathf.Max(0, payload.points);
                entryCost = payload.entryCost > 0 ? payload.entryCost : 100;
                winReward = payload.winReward > 0 ? payload.winReward : 200;

                if (!string.IsNullOrEmpty(payload.gameId)) gameId = payload.gameId;
                if (!string.IsNullOrEmpty(payload.gameName)) gameName = payload.gameName;
                if (!string.IsNullOrEmpty(payload.bundlePath)) bundlePath = payload.bundlePath;
                if (!string.IsNullOrEmpty(payload.sceneName)) sceneName = payload.sceneName;

                SaveToPlayerPrefs();
                UpdateUI();
            }
        }
        catch (Exception e)
        {
            Debug.LogError($"UnityMultiGameBridge: Error parsing user data from Flutter: {e.Message}");
        }
    }

    public void SetFriendsFromFlutter(string jsonMessage)
    {
        try
        {
            var payload = JsonUtility.FromJson<FlutterFriendsPayload>(jsonMessage);
            friends = payload != null && payload.friends != null
                ? new List<FlutterFriendData>(payload.friends)
                : new List<FlutterFriendData>();
            Debug.Log($"UnityMultiGameBridge: Received {friends.Count} friends from Flutter");
        }
        catch (Exception e)
        {
            Debug.LogError($"UnityMultiGameBridge: Failed to parse friends: {e.Message}");
        }
    }

    public void OnInviteReceived(string jsonMessage)
    {
        var gameManager = GameObject.Find("GameManager");
        if (gameManager != null)
            gameManager.SendMessage("JoinInviteFromFlutter", jsonMessage, SendMessageOptions.DontRequireReceiver);
    }

    /// <summary>
    /// تحديث النقاط فقط من Flutter (للمزامنة الحية)
    /// </summary>
    public void SetPlayerPointsFromFlutter(string pointsString)
    {
        if (int.TryParse(pointsString, out int points))
        {
            currentPoints = Mathf.Max(0, points);
            PlayerPrefs.SetInt("playerPoints", currentPoints);
            PlayerPrefs.Save();
            UpdateUI();
            Debug.Log($"UnityMultiGameBridge: Points updated from Flutter: {currentPoints}");
        }
        else
        {
            Debug.LogError($"UnityMultiGameBridge: Invalid points value: {pointsString}");
        }
    }

    /// <summary>
    /// يتم استدعاؤها عند فوز اللاعب في اللعبة لتحديث النقاط في Flutter و Firestore
    /// </summary>
    public void OnPlayerWon()
    {
        var gameManager = GameObject.Find("GameManager")?.GetComponent<GameManager>();
        if (gameManager == null || string.IsNullOrEmpty(gameManager.ActiveMatchId))
        {
            Debug.LogError("UnityMultiGameBridge: Cannot report win without an active match");
            return;
        }
        gameManager.ReportPlayerWon(gameManager.ActiveMatchId);
    }

    /// <summary>
    /// يتم استدعاؤها عند خسارة اللاعب في اللعبة
    /// </summary>
    public void OnPlayerLost()
    {
        var gameManager = GameObject.Find("GameManager")?.GetComponent<GameManager>();
        if (gameManager == null || string.IsNullOrEmpty(gameManager.ActiveMatchId))
        {
            Debug.LogError("UnityMultiGameBridge: Cannot report loss without an active match");
            return;
        }
        gameManager.ReportPlayerLost(gameManager.ActiveMatchId);
    }

    /// <summary>
    /// إغلاق اللعبة والعودة إلى تطبيق Flutter
    /// </summary>
    public void CloseGameAndReturnToFlutter()
    {
        var message = JsonUtility.ToJson(new GameEventPayload
        {
            action = "close_unity",
            gameId = gameId,
        });

        SendToFlutter(message);
    }

    private void SendToFlutter(string jsonString)
    {
#if UNITY_ANDROID && !UNITY_EDITOR
        try
        {
            using (var javaClass = new AndroidJavaClass("com.royaldoor.live.MainActivity"))
            {
                javaClass.CallStatic("sendUnityMessageToFlutter", jsonString);
            }
        }
        catch (Exception e)
        {
            Debug.LogError($"UnityMultiGameBridge: Failed to send to Android Flutter: {e.Message}");
        }
#else
        Debug.Log($"UnityMultiGameBridge (Editor Sim): Sending to Flutter: {jsonString}");
#endif
    }

    private void UpdateUI()
    {
        if (nameText != null) nameText.text = playerName;
        if (pointsText != null) pointsText.text = currentPoints.ToString();
        if (entryCostText != null) entryCostText.text = entryCost.ToString();
        if (winRewardText != null) winRewardText.text = winReward.ToString();
    }

    private void SaveToPlayerPrefs()
    {
        PlayerPrefs.SetString("playerName", playerName);
        PlayerPrefs.SetString("playerPhotoUrl", profilePicUrl);
        PlayerPrefs.SetInt("playerPoints", currentPoints);
        PlayerPrefs.SetInt("entryCost", entryCost);
        PlayerPrefs.SetInt("winReward", winReward);
        PlayerPrefs.SetString("gameId", gameId);
        PlayerPrefs.SetString("bundlePath", bundlePath);
        PlayerPrefs.Save();
    }

    private void LoadFromPlayerPrefs()
    {
        playerName = PlayerPrefs.GetString("playerName", "اللاعب");
        profilePicUrl = PlayerPrefs.GetString("playerPhotoUrl", "");
        currentPoints = PlayerPrefs.GetInt("playerPoints", 0);
        entryCost = PlayerPrefs.GetInt("entryCost", 100);
        winReward = PlayerPrefs.GetInt("winReward", 200);
        gameId = PlayerPrefs.GetString("gameId", "royal_snake");
        bundlePath = PlayerPrefs.GetString("bundlePath", "");
        UpdateUI();
    }

    [Serializable]
    private class UserDataPayload
    {
        public string type;          // "PLAYER_DATA" - التنسيق الجديد
        public string action;        // للاستمرارية مع التنسيق القديم
        public string userId;
        public string name;
        public string profilePic;
        public int points;
        public int entryCost;
        public int winReward;
        public string gameId;
        public string gameName;
        public string bundlePath;
        public string sceneName;
    }

    [Serializable]
    private class GameEventPayload
    {
        public string action;
        public string gameId;
        public int reward;
        public int currentPoints;
    }
}

[Serializable]
public class FlutterFriendData
{
    public string userId;
    public string name;
    public string profilePic;
}

[Serializable]
public class FlutterFriendsPayload
{
    public FlutterFriendData[] friends;
}

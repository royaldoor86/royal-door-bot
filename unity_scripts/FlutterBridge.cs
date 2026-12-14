using System;
using System.Collections;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.UI;
using UnityEngine.Networking;
using TMPro;

/// <summary>
/// هذا السكريبت يربط واجهة Unity مع Flutter بعرض الاسم والنقاط وصورة الملف الشخصي
/// قم بربط هذا السكريبت بالـ GameObject المسسمى [MenuManager]
/// </summary>
public class FlutterBridge : MonoBehaviour
{
    private static FlutterBridge _instance;
    public static FlutterBridge Instance => _instance;

    [Header("UI References")]
    public TextMeshProUGUI playerNameText;
    public TextMeshProUGUI playerPointsText;
    public Image profileImage;

    [Header("بيانات اللاعب الحالية")]
    public string playerName = "اللاعب";
    public int playerPoints = 0;
    public string profilePicUrl = "";
    public List<FlutterFriendData> friends = new List<FlutterFriendData>();

    private void Awake()
    {
        if (_instance != null && _instance != this)
        {
            Destroy(gameObject);
            return;
        }
        _instance = this;
        DontDestroyOnLoad(gameObject);
    }

    private void Start()
    {
        try
        {
            // 1. القراءة الفورية من PlayerPrefs لضمان ظهور البيانات حتى قبل وصول رسالة الشوكة
            LoadFromPlayerPrefs();

            // 2. إعلام Flutter أن Unity جاهزة
            SendToFlutter("{\"action\":\"UnityReady\"}");
            SendToFlutter("{\"action\":\"setUserData\"}");
        }
        catch (System.Exception e)
        {
            Debug.LogError($"FlutterBridge.Start error: {e.Message}");
        }
    }

    /// <summary>
    /// استقبال البيانات من Flutter عبر الدالة الرئيسية SetUserDataFromFlutter
    /// </summary>
    public void SetUserDataFromFlutter(string jsonMessage)
    {
        ProcessUserDataJson(jsonMessage);
    }

    /// <summary>
    /// استقبال البيانات عبر SetPlayerInfoFromFlutter (للتوافق المعياري)
    /// </summary>
    public void SetPlayerInfoFromFlutter(string jsonMessage)
    {
        ProcessUserDataJson(jsonMessage);
    }

    /// <summary>
    /// استقبال البيانات عبر SetUserData (اسم بديلي إضافي)
    /// </summary>
    public void SetUserData(string jsonMessage)
    {
        ProcessUserDataJson(jsonMessage);
    }

    /// <summary>
    /// تحديث النقاط فقط من Flutter (للمزامنة الحية)
    /// </summary>
    public void SetPlayerPointsFromFlutter(string pointsString)
    {
        if (int.TryParse(pointsString, out int points))
        {
            playerPoints = Mathf.Max(0, points);
            PlayerPrefs.SetInt("playerPoints", playerPoints);
            PlayerPrefs.Save();
            UpdateUI();
            Debug.Log($"FlutterBridge: Points updated from Flutter: {playerPoints}");
        }
        else
        {
            Debug.LogError($"FlutterBridge: Invalid points value: {pointsString}");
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
            Debug.Log($"FlutterBridge: Received {friends.Count} friends from Flutter");
        }
        catch (Exception e)
        {
            Debug.LogError($"FlutterBridge: Failed to parse friends: {e.Message}");
        }
    }

    public void OnInviteReceived(string jsonMessage)
    {
        var gameManager = GameObject.Find("GameManager");
        if (gameManager != null)
            gameManager.SendMessage("JoinInviteFromFlutter", jsonMessage, SendMessageOptions.DontRequireReceiver);
    }

    private void ProcessUserDataJson(string jsonMessage)
    {
        try
        {
            Debug.Log($"FlutterBridge: Received JSON: {jsonMessage}");
            
            // دعم تنسيق JSON الجديد مع حقل type
            var payload = JsonUtility.FromJson<UserDataPayload>(jsonMessage);

            if (payload != null)
            {
                // حفظ userId إذا كان موجوداً
                if (!string.IsNullOrEmpty(payload.userId))
                {
                    PlayerPrefs.SetString("currentUserId", payload.userId);
                    Debug.Log($"FlutterBridge: Saved userId to PlayerPrefs: {payload.userId}");
                }

                playerName = !string.IsNullOrEmpty(payload.name) ? payload.name : "اللاعب";
                playerPoints = payload.points >= 0 ? payload.points : 0;
                // Use profilePic as the primary field, fallback to imageUrl for compatibility
                profilePicUrl = !string.IsNullOrEmpty(payload.profilePic) ? payload.profilePic : (!string.IsNullOrEmpty(payload.imageUrl) ? payload.imageUrl : "");

                // حفظ في PlayerPrefs للسرعة المستقبليّة
                SaveToPlayerPrefs();

                // تحديث واجهة المستخدم
                UpdateUI();
                
                Debug.Log($"FlutterBridge: Player data updated - Name: {playerName}, Points: {playerPoints}, ProfilePic: {profilePicUrl}");
            }
        }
        catch (Exception e)
        {
            Debug.LogError($"FlutterBridge: Error processing JSON: {e.Message}");
        }
    }

    private void UpdateUI()
    {
        // تحديث نص الاسم
        if (playerNameText != null)
        {
            playerNameText.text = playerName;
        }

        // تحديث نص النقاط
        if (playerPointsText != null)
        {
            playerPointsText.text = playerPoints.ToString();
        }

        // تحميل صورة الملف الشخصي من الرابط
        if (profileImage != null && !string.IsNullOrEmpty(profilePicUrl))
        {
            StartCoroutine(DownloadImage(profilePicUrl));
        }
        else if (profileImage != null)
        {
            // Show default/placeholder if no profilePic URL
            profileImage.sprite = null;
        }
    }

    private IEnumerator DownloadImage(string url)
    {
        if (string.IsNullOrEmpty(url))
        {
            Debug.LogWarning("FlutterBridge: Empty URL provided for profile image");
            yield break;
        }

        using (UnityWebRequest request = UnityWebRequestTexture.GetTexture(url))
        {
            request.timeout = 15; // 15 seconds timeout

            yield return request.SendWebRequest();

            if (request.result == UnityWebRequest.Result.Success)
            {
                Texture2D texture = ((DownloadHandlerTexture)request.downloadHandler).texture;

                // Create sprite with proper settings
                Sprite sprite = Sprite.Create(
                    texture,
                    new Rect(0, 0, texture.width, texture.height),
                    new Vector2(0.5f, 0.5f)
                );

                if (profileImage != null)
                {
                    profileImage.sprite = sprite;
                    Debug.Log($"FlutterBridge: Profile image loaded successfully from {url}");
                }
            }
            else
            {
                Debug.LogWarning($"FlutterBridge: Failed to load profile image: {request.error} | URL: {url}");
                // Keep the existing sprite or set to null to show placeholder
                if (profileImage != null)
                {
                    // profileImage.sprite = null; // Uncomment to show placeholder on error
                }
            }
        }
    }

    private void SaveToPlayerPrefs()
    {
        PlayerPrefs.SetString("playerName", playerName);
        PlayerPrefs.SetInt("playerPoints", playerPoints);
        PlayerPrefs.SetString("playerPhotoUrl", profilePicUrl);
        PlayerPrefs.Save();
    }

    private void LoadFromPlayerPrefs()
    {
        playerName = PlayerPrefs.GetString("playerName", "اللاعب");
        playerPoints = PlayerPrefs.GetInt("playerPoints", 100);
        profilePicUrl = PlayerPrefs.GetString("playerPhotoUrl", "");
        UpdateUI();
    }

    private void SendToFlutter(string jsonMessage)
    {
#if UNITY_ANDROID && !UNITY_EDITOR
        try
        {
            using (var javaClass = new AndroidJavaClass("com.royaldoor.live.MainActivity"))
            {
                javaClass.CallStatic("sendUnityMessageToFlutter", jsonMessage);
            }
        }
        catch (Exception e)
        {
            Debug.LogError($"FlutterBridge: Failed to send to Flutter: {e.Message}");
        }
#else
        Debug.Log($"FlutterBridge (Editor): Sending to Flutter: {jsonMessage}");
#endif
    }

    [Serializable]
    private class UserDataPayload
    {
        public string type;          // "PLAYER_DATA" - التنسيق الجديد
        public string action;        // للاستمرارية مع التنسيق القديم
        public string userId;
        public string name;
        // profilePic is the primary field for user's profile picture URL from Firestore
        public string profilePic;
        // imageUrl is kept for backward compatibility but profilePic should be used
        public string imageUrl;
        public int points;
        public int entryCost;
        public int winReward;
        public string gameId;
    }
}

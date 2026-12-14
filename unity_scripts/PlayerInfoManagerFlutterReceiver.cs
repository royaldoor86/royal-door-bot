using System;
using UnityEngine;

public sealed class PlayerInfoManagerFlutterReceiver : MonoBehaviour
{
    private PlayerInfoManager _playerInfoManager;
    private string _playerName = "اللاعب";
    private string _imageUrl = "";
    private int _points;
    public int EntryCost { get; private set; }
    public int WinReward { get; private set; }
    public string UserId { get; private set; } = "";

    private void Awake()
    {
        _playerInfoManager = GetComponent<PlayerInfoManager>();
        if (_playerInfoManager == null)
        {
            Debug.LogError("PlayerInfoManager component is missing on this GameObject");
        }
    }

    public void SetPlayerInfoFromFlutter(string json)
    {
        try
        {
            var info = JsonUtility.FromJson<PlayerInfoPayload>(json);
            if (info == null) throw new FormatException("Player info JSON is empty");
            _playerName = info.name ?? "اللاعب";
            _imageUrl = info.imageUrl ?? "";
            _points = Mathf.Max(0, info.points);
            ApplyPlayerInfo();
        }
        catch (Exception exception)
        {
            Debug.LogError($"Invalid player info from Flutter: {exception.Message}");
        }
    }

    public void SetUserDataFromFlutter(string json)
    {
        try
        {
            var data = JsonUtility.FromJson<PlayerInfoPayload>(json);
            if (data == null) throw new FormatException("User data JSON is empty");

            UserId = data.userId ?? "";
            _playerName = data.name ?? "اللاعب";
            // profilePic is the primary field from Firestore
            _imageUrl = !string.IsNullOrEmpty(data.profilePic)
                ? data.profilePic
                : (!string.IsNullOrEmpty(data.imageUrl) ? data.imageUrl : "");
            _points = Mathf.Max(0, data.points);
            EntryCost = Mathf.Max(0, data.entryCost);
            WinReward = Mathf.Max(0, data.winReward);

            if (!string.IsNullOrEmpty(UserId))
                PlayerPrefs.SetString("currentUserId", UserId);
            PlayerPrefs.SetString("playerName", _playerName);
            PlayerPrefs.SetString("playerPhotoUrl", _imageUrl);
            PlayerPrefs.SetInt("playerPoints", _points);
            PlayerPrefs.SetInt("entryCost", EntryCost);
            PlayerPrefs.SetInt("winReward", WinReward);
            PlayerPrefs.SetString("gameId", data.gameId ?? "royal_snake");
            PlayerPrefs.Save();

            ApplyPlayerInfo();
            Debug.Log($"PlayerInfoManagerFlutterReceiver: User data received; points={_points}, entry={EntryCost}, reward={WinReward}");
        }
        catch (Exception exception)
        {
            Debug.LogError($"Invalid user data from Flutter: {exception.Message}");
        }
    }

    public void SetPlayerPointsFromFlutter(string points)
    {
        if (!int.TryParse(points, out var parsedPoints) || parsedPoints < 0)
        {
            Debug.LogError("Invalid player points received from Flutter");
            return;
        }
        _points = parsedPoints;
        ApplyPlayerInfo();
    }

    private void ApplyPlayerInfo()
    {
        if (_playerInfoManager != null)
        {
            _playerInfoManager.SetPlayerInfo(_playerName, _imageUrl, _points);
        }
    }

    [Serializable]
    private sealed class PlayerInfoPayload
    {
        public string type;          // "PLAYER_DATA" - التنسيق الجديد
        public string action;        // للاستمرارية مع التنسيق القديم
        public string userId;
        public string name;
        public string imageUrl;
        public string profilePic;
        public int points;
        public int entryCost;
        public int winReward;
        public string gameId;
    }
}
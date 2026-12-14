using UnityEngine;

public class FlutterPlayerDataLoader : MonoBehaviour
{
    private static FlutterPlayerDataLoader _instance;
    public static FlutterPlayerDataLoader Instance => _instance;

    private string _playerName = "اللاعب";
    private string _playerPhotoUrl = "";
    private int _playerPoints = 0;
    private string _gameId = "royal_snake";

    private void Awake()
    {
        if (_instance != null && _instance != this)
        {
            Destroy(gameObject);
            return;
        }
        _instance = this;
        DontDestroyOnLoad(gameObject);
        LoadPlayerData();
    }

    private void LoadPlayerData()
    {
        // قراءة البيانات من PlayerPrefs
        _playerName = PlayerPrefs.GetString("playerName", "اللاعب");
        _playerPhotoUrl = PlayerPrefs.GetString("playerPhotoUrl", "");
        _playerPoints = PlayerPrefs.GetInt("playerPoints", 0);
        _gameId = PlayerPrefs.GetString("gameId", "royal_snake");

        Debug.Log($"FlutterPlayerDataLoader: Loaded - Name: {_playerName}, Points: {_playerPoints}, GameID: {_gameId}");

        // إرسال البيانات إلى GameManager إذا موجود
        var gameManager = FindObjectOfType<GameManager>();
        if (gameManager != null)
        {
            gameManager.SetPlayerPoints(_playerPoints);
            Debug.Log($"FlutterPlayerDataLoader: Sent {_playerPoints} points to GameManager");
        }
    }

    public void SetPlayerInfoFromFlutter(string json)
    {
        try
        {
            var data = JsonUtility.FromJson<PlayerInfoData>(json);
            if (data != null)
            {
                _playerName = data.name ?? "اللاعب";
                _playerPhotoUrl = data.imageUrl ?? "";
                _playerPoints = Mathf.Max(0, data.points);
                _gameId = data.gameId ?? "royal_snake";

                // حفظ في PlayerPrefs
                PlayerPrefs.SetString("playerName", _playerName);
                PlayerPrefs.SetString("playerPhotoUrl", _playerPhotoUrl);
                PlayerPrefs.SetInt("playerPoints", _playerPoints);
                PlayerPrefs.SetString("gameId", _gameId);
                PlayerPrefs.Save();

                Debug.Log($"FlutterPlayerDataLoader: Received from Flutter - Name: {_playerName}, Points: {_playerPoints}");

                // إرسال إلى GameManager
                var gameManager = FindObjectOfType<GameManager>();
                if (gameManager != null)
                {
                    gameManager.SetPlayerPoints(_playerPoints);
                    Debug.Log($"FlutterPlayerDataLoader: Sent {_playerPoints} points to GameManager");
                }
            }
        }
        catch (System.Exception e)
        {
            Debug.LogError($"FlutterPlayerDataLoader: Failed to parse JSON: {e.Message}");
        }
    }

    public void SetPlayerPointsFromFlutter(string pointsString)
    {
        if (int.TryParse(pointsString, out int points))
        {
            _playerPoints = Mathf.Max(0, points);
            PlayerPrefs.SetInt("playerPoints", _playerPoints);
            PlayerPrefs.Save();

            var gameManager = FindObjectOfType<GameManager>();
            if (gameManager != null)
            {
                gameManager.SetPlayerPoints(_playerPoints);
                Debug.Log($"FlutterPlayerDataLoader: Set {_playerPoints} points to GameManager");
            }
        }
    }

    public void OnBackPressed()
    {
        Debug.Log("FlutterPlayerDataLoader: Back pressed - returning to Flutter");
        FlutterMessageBridge.SendMessageToFlutter("{\"action\":\"close_unity\"}");
    }

    public int GetPlayerPoints()
    {
        return _playerPoints;
    }

    public string GetPlayerName()
    {
        return _playerName;
    }

    public string GetPlayerPhotoUrl()
    {
        return _playerPhotoUrl;
    }

    [System.Serializable]
    private class PlayerInfoData
    {
        public string name;
        public string imageUrl;
        public int points;
        public string gameId;
    }
}

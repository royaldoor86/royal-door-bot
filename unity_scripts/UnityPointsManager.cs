using UnityEngine;
using UnityEngine.Android;

public class UnityPointsManager : MonoBehaviour
{
    private static UnityPointsManager _instance;
    public static UnityPointsManager Instance => _instance;

    private int _playerPoints = 0;
    private const int ENTRY_FEE = 10; // رسوم الدخول
    private bool _pointsDeducted = false;

    private void Awake()
    {
        if (_instance != null && _instance != this)
        {
            Destroy(gameObject);
            return;
        }
        _instance = this;
        DontDestroyOnLoad(gameObject);
        LoadPlayerPoints();
    }

    private void LoadPlayerPoints()
    {
        // قراءة النقاط من PlayerPrefs (التي كتبها Flutter)
        _playerPoints = PlayerPrefs.GetInt("playerPoints", 0);
        int entryFee = PlayerPrefs.GetInt("entryFee", ENTRY_FEE);
        
        Debug.Log($"UnityPointsManager: Loaded points = {_playerPoints}, Entry fee = {entryFee}");
    }

    public int GetPlayerPoints()
    {
        return _playerPoints;
    }

    public bool CanAffordEntry()
    {
        return _playerPoints >= ENTRY_FEE;
    }

    public bool DeductEntryFee()
    {
        if (_pointsDeducted)
        {
            Debug.Log("UnityPointsManager: Entry fee already deducted");
            return true;
        }

        if (!CanAffordEntry())
        {
            Debug.Log($"UnityPointsManager: Cannot afford entry fee. Points: {_playerPoints}, Fee: {ENTRY_FEE}");
            return false;
        }

        _playerPoints -= ENTRY_FEE;
        _pointsDeducted = true;
        
        // حفظ في PlayerPrefs
        PlayerPrefs.SetInt("playerPoints", _playerPoints);
        PlayerPrefs.Save();

        Debug.Log($"UnityPointsManager: Deducted {ENTRY_FEE} points. New balance: {_playerPoints}");

        // إخبار Flutter بالخصم
        if (Application.platform == RuntimePlatform.Android)
        {
            using (AndroidJavaClass unityPlayer = new AndroidJavaClass("com.unity3d.player.UnityPlayer"))
            using (AndroidJavaObject currentActivity = unityPlayer.GetStatic<AndroidJavaObject>("currentActivity"))
            {
                if (currentActivity != null)
                {
                    try
                    {
                        currentActivity.Call<bool>("deductPointsFromUnity", ENTRY_FEE);
                        Debug.Log("UnityPointsManager: Notified Flutter of deduction");
                    }
                    catch (System.Exception e)
                    {
                        Debug.LogError($"UnityPointsManager: Failed to notify Flutter: {e.Message}");
                    }
                }
            }
        }

        return true;
    }

    public void UpdatePointsAfterGame(int newBalance)
    {
        _playerPoints = newBalance;
        PlayerPrefs.SetInt("playerPoints", _playerPoints);
        PlayerPrefs.Save();

        Debug.Log($"UnityPointsManager: Updated balance to {_playerPoints}");

        // إخبار Flutter بالتحديث
        if (Application.platform == RuntimePlatform.Android)
        {
            using (AndroidJavaClass unityPlayer = new AndroidJavaClass("com.unity3d.player.UnityPlayer"))
            using (AndroidJavaObject currentActivity = unityPlayer.GetStatic<AndroidJavaObject>("currentActivity"))
            {
                if (currentActivity != null)
                {
                    try
                    {
                        currentActivity.Call("updatePointsFromUnity", newBalance);
                        Debug.Log("UnityPointsManager: Notified Flutter of balance update");
                    }
                    catch (System.Exception e)
                    {
                        Debug.LogError($"UnityPointsManager: Failed to notify Flutter: {e.Message}");
                    }
                }
            }
        }
    }

    public void ResetDeduction()
    {
        _pointsDeducted = false;
        Debug.Log("UnityPointsManager: Reset deduction flag");
    }
}

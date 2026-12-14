using System.Collections;
using UnityEngine;

public sealed class FlutterMessageBridge : MonoBehaviour
{
    private static FlutterMessageBridge _instance;

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
    private static void CreateBridge()
    {
        if (_instance != null) return;
        var bridgeObject = new GameObject(nameof(FlutterMessageBridge));
        bridgeObject.AddComponent<FlutterMessageBridge>();
    }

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

    private IEnumerator Start()
    {
        yield return null;
        SendMessageToFlutter("{\"action\":\"UnityReady\"}");
    }

    public static void SendMessageToFlutter(string message)
    {
#if UNITY_ANDROID && !UNITY_EDITOR
        try
        {
            using (var activity = new AndroidJavaClass("com.royaldoor.live.MainActivity"))
            {
                activity.CallStatic("sendUnityMessageToFlutter", message);
            }
        }
        catch (System.Exception exception)
        {
            Debug.LogError($"Flutter message bridge failed: {exception.Message}");
        }
#else
        Debug.Log($"Unity -> Flutter: {message}");
#endif
    }
}
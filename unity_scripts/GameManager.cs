using UnityEngine;
using Photon.Pun;
using Photon.Realtime;
using System.Collections.Generic;
using System;
using System.Collections;
using System.Globalization;
using System.Text;

/// GameManager للتعامل مع Flutter و Photon
/// GameManager for handling Flutter and Photon communication
public class GameManager : MonoBehaviourPunCallbacks
{
    // خصائص الغرفة المخصصة
    private const string ROOM_PLAYER_COUNT_KEY = "playerCount";
    private const string ROOM_ENTRY_POINTS_KEY = "entryPoints";
    private const string ROOM_SENDER_ID_KEY = "senderId";

    // البيانات المحفوظة
    private int _expectedPlayerCount = 2;
    private int _expectedEntryPoints = 100;
    private string _currentRoomName = "";
    private string _currentInviteId = "";
    private string _pendingInviteReceiverId = "";
    private string _gameId = "royal_snake";
    public bool EntryPointsApproved { get; private set; }
    public int ConfirmedBalance { get; private set; }
    public string ActiveMatchId { get; private set; }
    private int _activeEntryPoints;

    public event Action<bool, int, string> EntryPointsDecisionReceived;

    /// استقبال الرسائل من Flutter
    /// Receive messages from Flutter
    public void OnFlutterMessage(string message)
    {
        Debug.Log($"Received from Flutter: {message}");

        try
        {
            // تحليل JSON
            var data = JsonUtility.FromJson<MessageData>(message);
            
            if (data == null)
            {
                Debug.LogError("Failed to parse message from Flutter");
                var errorData = new Dictionary<string, object>
                {
                    { "message", "Invalid JSON format" }
                };
                SendToFlutter("error", errorData);
                return;
            }

            // معالجة حسب الإجراء
            switch (data.action)
            {
                case "create_room":
                    HandleCreateRoom(data);
                    break;
                case "join_room":
                    HandleJoinRoom(data);
                    break;
                case "leave_game":
                    HandleLeaveGame();
                    break;
                case "invite_data":
                    HandleInviteData(data);
                    break;
                default:
                    Debug.LogWarning($"Unknown action: {data.action}");
                    break;
            }
        }
        catch (System.Exception e)
        {
            Debug.LogError($"Error processing Flutter message: {e.Message}");
            SendToFlutter("error", new { message = e.Message });
        }
    }

    /// إنشاء غرفة جديدة
    /// Create new room
    private void HandleCreateRoom(MessageData data)
    {
        try
        {
            // حفظ البيانات المتوقعة
            _expectedPlayerCount = data.playerCount ?? 2;
            _expectedEntryPoints = data.entryPoints ?? 100;
            _currentRoomName = data.roomName ?? $"room_{System.DateTime.Now.Ticks}";
            _currentInviteId = "";

            Debug.Log($"Creating room: {_currentRoomName}");
            Debug.Log($"Expected players: {_expectedPlayerCount}");
            Debug.Log($"Expected entry points: {_expectedEntryPoints}");

            // إعداد خصائص الغرفة
            RoomOptions roomOptions = new RoomOptions();
            roomOptions.MaxPlayers = (byte)_expectedPlayerCount;
            roomOptions.CustomRoomProperties = new Hashtable {
                { ROOM_PLAYER_COUNT_KEY, _expectedPlayerCount },
                { ROOM_ENTRY_POINTS_KEY, _expectedEntryPoints },
                { ROOM_SENDER_ID_KEY, PhotonNetwork.LocalPlayer.UserId }
            };
            roomOptions.CustomRoomPropertiesForLobby = new string[] {
                ROOM_PLAYER_COUNT_KEY,
                ROOM_ENTRY_POINTS_KEY
            };

            // إنشاء الغرفة
            PhotonNetwork.CreateRoom(_currentRoomName, roomOptions);
            
            Debug.Log("Room creation request sent to Photon");
        }
        catch (System.Exception e)
        {
            Debug.LogError($"Error creating room: {e.Message}");
            var errorData = new Dictionary<string, object>
            {
                { "message", $"Failed to create room: {e.Message}" }
            };
            SendToFlutter("room_failed", errorData);
        }
    }

    /// الانضمام إلى غرفة موجودة
    /// Join existing room
    private void HandleJoinRoom(MessageData data)
    {
        try
        {
            // حفظ البيانات المتوقعة
            _expectedPlayerCount = data.playerCount ?? 2;
            _expectedEntryPoints = data.entryPoints ?? 100;
            _currentRoomName = data.roomName;
            _currentInviteId = data.inviteId ?? "";

            Debug.Log($"Joining room: {_currentRoomName}");
            Debug.Log($"Expected players: {_expectedPlayerCount}");
            Debug.Log($"Expected entry points: {_expectedEntryPoints}");

            // الانضمام للغرفة
            PhotonNetwork.JoinRoom(_currentRoomName);
            
            Debug.Log("Room join request sent to Photon");
        }
        catch (System.Exception e)
        {
            Debug.LogError($"Error joining room: {e.Message}");
            var errorData = new Dictionary<string, object>
            {
                { "message", $"Failed to join room: {e.Message}" },
                { "inviteId", _currentInviteId }
            };
            SendToFlutter("room_failed", errorData);
        }
    }

    /// معالجة بيانات الدعوة
    /// Handle invite data
    private void HandleInviteData(MessageData data)
    {
        try
        {
            // حفظ البيانات المتوقعة
            _expectedPlayerCount = data.playerCount ?? 2;
            _expectedEntryPoints = data.entryPoints ?? 250;
            _currentRoomName = data.roomName;

            Debug.Log($"Received invite data for room: {_currentRoomName}");
            Debug.Log($"Expected players: {_expectedPlayerCount}");
            Debug.Log($"Expected entry points: {_expectedEntryPoints}");

            // هنا يمكن إضافة منطق إضافي حسب الحاجة
            // مثل عرض UI للدعوة قبل الانضمام
        }
        catch (System.Exception e)
        {
            Debug.LogError($"Error handling invite data: {e.Message}");
        }
    }

    /// مغادرة اللعبة
    /// Leave game
    private void HandleLeaveGame()
    {
        try
        {
            Debug.Log("Leaving game");
            if (EntryPointsApproved && !string.IsNullOrEmpty(ActiveMatchId))
            {
                RequestEntryPointsRefund(_activeEntryPoints, ActiveMatchId);
                EntryPointsApproved = false;
            }
            
            if (PhotonNetwork.InRoom)
            {
                PhotonNetwork.LeaveRoom();
            }
            
            // إرسال close_unity إلى Flutter
            SendToFlutter("close_unity", new { });
        }
        catch (System.Exception e)
        {
            Debug.LogError($"Error leaving game: {e.Message}");
        }
    }

    // Photon Callbacks

    public override void OnCreatedRoom()
    {
        Debug.Log("OnCreatedRoom: Room created successfully");
        
        // إرسال room_created إلى Flutter
        var roomData = new Dictionary<string, object>
        {
            { "roomName", _currentRoomName },
            { "playerCount", _expectedPlayerCount },
            { "entryPoints", _expectedEntryPoints }
        };
        SendToFlutter("room_created", roomData);
        if (!string.IsNullOrEmpty(_pendingInviteReceiverId))
        {
            SendInviteRequest(_pendingInviteReceiverId);
            _pendingInviteReceiverId = "";
        }
    }

    public override void OnJoinedRoom()
    {
        Debug.Log("OnJoinedRoom: Joined room successfully");
        
        // التحقق من خصائص الغرفة
        if (PhotonNetwork.CurrentRoom != null)
        {
            var customProps = PhotonNetwork.CurrentRoom.CustomProperties;
            
            int roomPlayerCount = 0;
            int roomEntryPoints = 0;
            
            if (customProps.ContainsKey(ROOM_PLAYER_COUNT_KEY))
            {
                roomPlayerCount = (int)customProps[ROOM_PLAYER_COUNT_KEY];
            }
            
            if (customProps.ContainsKey(ROOM_ENTRY_POINTS_KEY))
            {
                roomEntryPoints = (int)customProps[ROOM_ENTRY_POINTS_KEY];
            }
            
            Debug.Log($"Room properties - PlayerCount: {roomPlayerCount}, EntryPoints: {roomEntryPoints}");
            
            // التحقق من تطابق البيانات
            if (roomPlayerCount != _expectedPlayerCount)
            {
                Debug.LogError($"Player count mismatch! Expected: {_expectedPlayerCount}, Actual: {roomPlayerCount}");
                var errorData = new Dictionary<string, object>
                {
                    { "message", $"Player count mismatch: Expected {_expectedPlayerCount}, but room has {roomPlayerCount}" },
                    { "inviteId", _currentInviteId }
                };
                SendToFlutter("room_failed", errorData);
                PhotonNetwork.LeaveRoom();
                return;
            }

            if (roomEntryPoints != _expectedEntryPoints)
            {
                Debug.LogError($"Entry points mismatch! Expected: {_expectedEntryPoints}, Actual: {roomEntryPoints}");
                var errorData = new Dictionary<string, object>
                {
                    { "message", $"Entry points mismatch: Expected {_expectedEntryPoints}, but room has {roomEntryPoints}" },
                    { "inviteId", _currentInviteId }
                };
                SendToFlutter("room_failed", errorData);
                PhotonNetwork.LeaveRoom();
                return;
            }

            // إرسال room_joined إلى Flutter إذا كانت البيانات صحيحة
            var joinedData = new Dictionary<string, object>
            {
                { "roomName", _currentRoomName },
                { "playerCount", roomPlayerCount },
                { "entryPoints", roomEntryPoints },
                { "inviteId", _currentInviteId }
            };
            SendToFlutter("room_joined", joinedData);
        }
        else
        {
            Debug.LogError("CurrentRoom is null");
            SendToFlutter("room_failed", new { message = "CurrentRoom is null", inviteId = _currentInviteId });
        }
    }

    public override void OnJoinRoomFailed(short returnCode, string message)
    {
        Debug.LogError($"OnJoinRoomFailed: {returnCode} - {message}");

        // إرسال room_failed إلى Flutter
        var errorData = new Dictionary<string, object>
        {
            { "message", $"Failed to join room: {message} (Code: {returnCode})" },
            { "inviteId", _currentInviteId }
        };
        SendToFlutter("room_failed", errorData);
    }

    public override void OnCreateRoomFailed(short returnCode, string message)
    {
        Debug.LogError($"OnCreateRoomFailed: {returnCode} - {message}");

        // إرسال room_failed إلى Flutter
        var errorData = new Dictionary<string, object>
        {
            { "message", $"Failed to create room: {message} (Code: {returnCode})" }
        };
        SendToFlutter("room_failed", errorData);
    }

    public override void OnLeftRoom()
    {
        Debug.Log("OnLeftRoom: Left room successfully");

        // إرسال close_unity إلى Flutter
        var closeData = new Dictionary<string, object>();
        SendToFlutter("close_unity", closeData);
    }

    /// إرسال رسالة إلى Flutter
    /// Send message to Flutter
    private void SendToFlutter(string action, object data)
    {
        try
        {
            var fields = new Dictionary<string, object> { { "action", action } };
            if (data is IDictionary<string, object> dictionary)
            {
                foreach (var pair in dictionary) fields[pair.Key] = pair.Value;
            }
            else if (data != null)
            {
                foreach (var property in data.GetType().GetProperties())
                {
                    if (property.CanRead) fields[property.Name] = property.GetValue(data);
                }
            }

            var json = new StringBuilder("{");
            var first = true;
            foreach (var field in fields)
            {
                if (!first) json.Append(',');
                first = false;
                json.Append('"').Append(EscapeJson(field.Key)).Append("\":");
                var value = field.Value;
                if (value == null) json.Append("null");
                else if (value is bool || value is byte || value is short || value is int ||
                         value is long || value is float || value is double || value is decimal)
                    json.Append(Convert.ToString(value, CultureInfo.InvariantCulture));
                else json.Append('"').Append(EscapeJson(value.ToString())).Append('"');
            }
            json.Append('}');
            FlutterMessageBridge.SendMessageToFlutter(json.ToString());
            Debug.Log($"Sent to Flutter: {action}");
        }
        catch (System.Exception e)
        {
            Debug.LogError($"Error sending to Flutter: {e.Message}");
        }
    }

    private static string EscapeJson(string value)
    {
        return value.Replace("\\", "\\\\").Replace("\"", "\\\"")
            .Replace("\n", "\\n").Replace("\r", "\\r").Replace("\t", "\\t");
    }

    public void RequestEntryPoints(int amount, string matchId)
    {
        EntryPointsApproved = false;
        ActiveMatchId = matchId;
        _activeEntryPoints = amount;
        SendToFlutter("EntryPointsRequested", new { amount, matchId, gameId = _gameId });
    }

    public void ConfirmGameStartFromFlutter(string json)
    {
        try
        {
            var confirmation = JsonUtility.FromJson<GameStartConfirmation>(json);
            if (confirmation == null || confirmation.matchId != ActiveMatchId) return;
            EntryPointsApproved = confirmation.approved;
            ConfirmedBalance = confirmation.balance;
            EntryPointsDecisionReceived?.Invoke(
                confirmation.approved,
                confirmation.balance,
                confirmation.matchId);
        }
        catch (Exception exception)
        {
            Debug.LogError($"Invalid game start confirmation: {exception.Message}");
            EntryPointsApproved = false;
        }
    }

    public void ReportPlayerWon(string matchId)
    {
        SendToFlutter("PlayerWon", new { matchId, gameId = _gameId });
        EntryPointsApproved = false;
    }

    public void ReportPlayerLost(string matchId)
    {
        SendToFlutter("PlayerLost", new { matchId, gameId = _gameId });
        EntryPointsApproved = false;
    }

    public void RequestEntryPointsRefund(int amount, string matchId) =>
        SendToFlutter("EntryPointsRefundRequested", new { amount, matchId, gameId = _gameId });

    public void OpenUnityFriendsPicker()
    {
        SendToFlutter("OpenUnityFriendsPicker", new { gameId = _gameId });
    }

    public void RequestGameInviteFromUnity(string requestJson)
    {
        try
        {
            var request = JsonUtility.FromJson<FriendInviteRequest>(requestJson);
            if (request == null || string.IsNullOrEmpty(request.receiverId))
            {
                SendToFlutter("InviteFailed", new { message = "اختر صديقًا صالحًا للدعوة" });
                return;
            }

            if (!PhotonNetwork.InRoom)
            {
                _pendingInviteReceiverId = request.receiverId;
                HandleCreateRoom(new MessageData
                {
                    action = "create_room",
                    playerCount = 2,
                    entryPoints = _expectedEntryPoints
                });
                return;
            }

            SendInviteRequest(request.receiverId);
        }
        catch (Exception exception)
        {
            Debug.LogError($"Invalid friend invite request: {exception.Message}");
        }
    }

    private void SendInviteRequest(string receiverId)
    {
        SendToFlutter("SendGameInvite", new
        {
            receiverId,
            roomId = _currentRoomName,
            entryPoints = _expectedEntryPoints,
            gameId = _gameId
        });
    }

    public void JoinInviteFromFlutter(string inviteJson)
    {
        try
        {
            var invite = JsonUtility.FromJson<FlutterRoomInvite>(inviteJson);
            if (invite == null || string.IsNullOrEmpty(invite.roomId)) return;
            _currentInviteId = invite.inviteId ?? "";
            HandleJoinRoom(new MessageData
            {
                action = "join_room",
                roomName = invite.roomId,
                playerCount = 2,
                entryPoints = invite.entryPoints,
                inviteId = invite.inviteId
            });
        }
        catch (Exception exception)
        {
            Debug.LogError($"Invalid invite received from Flutter: {exception.Message}");
        }
    }

    public void OnInviteSentFromFlutter(string resultJson)
    {
        try
        {
            var result = JsonUtility.FromJson<InviteCreationResult>(resultJson);
            if (result != null)
                Debug.Log(result.success
                    ? $"Game invite created: {result.inviteId}"
                    : $"Game invite failed: {result.error}");
        }
        catch (Exception exception)
        {
            Debug.LogError($"Invalid invite result from Flutter: {exception.Message}");
        }
    }

    private void Start()
    {
        _gameId = PlayerPrefs.GetString("gameId", "royal_snake");
        // تهيئة Photon
        if (!PhotonNetwork.IsConnected)
        {
            PhotonNetwork.ConnectUsingSettings();
        }
    }

    private void OnDestroy()
    {
        // تنظيف
        if (PhotonNetwork.IsConnected)
        {
            PhotonNetwork.Disconnect();
        }
    }
}

[Serializable]
public class GameStartConfirmation
{
    public bool approved;
    public int balance;
    public string matchId;
}

/// فئة لبيانات الرسالة
/// Class for message data
[System.Serializable]
public class MessageData
{
    public string action;
    public string roomName;
    public int? playerCount;
    public int? entryPoints;
    public string inviteId;
}

[System.Serializable]
public class FriendInviteRequest
{
    public string receiverId;
}

[System.Serializable]
public class FlutterRoomInvite
{
    public string roomId;
    public string inviteId;
    public int entryPoints;
}

[System.Serializable]
public class InviteCreationResult
{
    public bool success;
    public string receiverId;
    public string inviteId;
    public string error;
}

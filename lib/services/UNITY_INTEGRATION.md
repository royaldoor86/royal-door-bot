# Unity Integration Guide

هذا الدليل يشرح كيفية تكامل Unity مع Flutter باستخدام UnityBridge.

## تثبيت التبعيات

أضف `flutter_unity_widget` إلى `pubspec.yaml`:

```yaml
dependencies:
  flutter_unity_widget: ^0.7.0+1
```

## UnityBridge - جسر الاتصال

UnityBridge هو خدمة singleton توفر اتصالاً ثنائي الاتجاه بين Flutter و Unity.

### الرسائل من Flutter إلى Unity

#### 1. create_room
إنشاء غرفة جديدة في Photon.

```json
{
  "action": "create_room",
  "roomName": "room_1234",
  "playerCount": 4,
  "entryPoints": 250
}
```

#### 2. join_room
الانضمام إلى غرفة موجودة.

```json
{
  "action": "join_room",
  "roomName": "room_1234",
  "playerCount": 4,
  "entryPoints": 250
}
```

#### 3. leave_game
مغادرة اللعبة الحالية.

```json
{
  "action": "leave_game"
}
```

#### 4. invite_data
إرسال بيانات دعوة إلى Unity.

```json
{
  "action": "invite_data",
  "roomName": "room_1234",
  "playerCount": 4,
  "entryPoints": 250
}
```

### الرسائل من Unity إلى Flutter

#### 1. room_created
عند إنشاء الغرفة بنجاح.

```json
{
  "action": "room_created",
  "roomName": "room_1234",
  "playerCount": 4,
  "entryPoints": 250
}
```

#### 2. room_joined
عند الانضمام للغرفة بنجاح.

```json
{
  "action": "room_joined",
  "roomName": "room_1234",
  "playerCount": 4,
  "entryPoints": 250
}
```

#### 3. room_failed
عند فشل إنشاء أو الانضمام للغرفة.

```json
{
  "action": "room_failed",
  "message": "Room is full"
}
```

#### 4. game_finished
عند انتهاء اللعبة.

```json
{
  "action": "game_finished",
  "score": 1000,
  "isWinner": true
}
```

#### 5. close_unity
طلب إغلاق شاشة Unity والعودة إلى Flutter.

```json
{
  "action": "close_unity"
}
```

## استخدام UnityBridge في Flutter

### مثال: إنشاء غرفة

```dart
import 'package:royaldoor/services/unity_bridge.dart';

final unityBridge = UnityBridge.instance;

await unityBridge.createRoom(
  roomName: 'my_room',
  playerCount: 4,
  entryPoints: 250,
);
```

### مثال: الاستماع للأحداث

```dart
// الاستماع لإنشاء الغرفة
unityBridge.onRoomCreated.listen((data) {
  print('Room created: ${data['roomName']}');
});

// الاستماع لفشل الغرفة
unityBridge.onRoomFailed.listen((data) {
  print('Room failed: ${data['message']}');
});

// الاستماع لإغلاق Unity
unityBridge.onCloseUnity.listen((data) {
  Navigator.pop(context);
});
```

## UnityGameScreen

شاشة Unity بملء الشاشة مع دعم البيانات الأولية.

```dart
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => UnityGameScreen(
      initialGameData: {
        'roomName': 'room_1234',
        'playerCount': 4,
        'entryPoints': 250,
      },
    ),
  ),
);
```

## إعداد Unity

### 1. إضافة flutter_unity_widget إلى Unity

- استورد `flutter_unity_widget` في مشروع Unity
- قم بتثبيت الـ plugin حسب التوثيق الرسمي

### 2. إنشاء GameObject مدير

أنشئ GameObject باسم `GameManager` وأضف السكريبت التالي:

```csharp
using UnityEngine;
using UnityEngine.Networking;
using System.Collections;

public class GameManager : MonoBehaviour
{
    // استقبال الرسائل من Flutter
    public void OnFlutterMessage(string message)
    {
        // تحليل JSON
        var data = JsonUtility.FromJson<MessageData>(message);
        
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
        }
    }
    
    void HandleCreateRoom(MessageData data)
    {
        // إنشاء غرفة Photon
        // ...
        
        // إرسال رد إلى Flutter
        SendMessageToFlutter("room_created", new {
            roomName = data.roomName,
            playerCount = data.playerCount,
            entryPoints = data.entryPoints
        });
    }
    
    void SendMessageToFlutter(string action, object data)
    {
        var message = new {
            action = action,
            ...data
        };
        
        var json = JsonUtility.ToJson(message);
        // إرسال إلى Flutter عبر flutter_unity_widget
        Application.ExternalEval($"SendMessageToFlutter('{json}')");
    }
}

[System.Serializable]
public class MessageData
{
    public string action;
    public string roomName;
    public int playerCount;
    public int entryPoints;
}
```

### 3. معالجة close_unity

عند إرسال `close_unity` من Unity، سيتم إغلاق شاشة Unity تلقائياً والعودة إلى الشاشة السابقة في Flutter.

```csharp
void CloseUnity()
{
    SendMessageToFlutter("close_unity", new { });
}
```

## مثال كامل: قبول دعوة

```dart
// في GameInviteService
Future<void> acceptGameInvite(String inviteId) async {
  // 1. جلب بيانات الدعوة
  final invite = await getInviteDetails(inviteId);
  
  // 2. تحديث الحالة
  await _firestore.collection('gameInvites').doc(inviteId).update({
    'status': 'accepted',
  });
  
  // 3. إرسال بيانات للغرفة
  await _unityBridge.sendInviteData(
    roomName: invite['roomName'],
    playerCount: invite['playerCount'],
    entryPoints: invite['entryPoints'],
  );
  
  // 4. فتح شاشة Unity
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => UnityGameScreen(
        initialGameData: invite,
      ),
    ),
  );
}
```

## ملاحظات مهمة

1. **Singleton Pattern**: UnityBridge يستخدم نمط Singleton، استخدم `UnityBridge.instance` للوصول إليه.

2. **تسجيل Controller**: يجب تسجيل UnityWidgetController عند إنشاء UnityWidget.

3. **JSON Format**: جميع الرسائل بصيغة JSON لضمان التوافق.

4. **Error Handling**: قم بمعالجة الأخطاء في Unity وإرسال `room_failed` عند حدوث مشاكل.

5. **Web Support**: على الويب، Unity غير مدعوم بشكل كامل، قم بإضافة fallback مناسب.

6. **Memory Management**: قم بإغلاق Streams عند عدم الحاجة لمنع تسرب الذاكرة.

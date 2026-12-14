# Unity games Flutter integration

## Existing Unity contract

This integration expects the existing Unity build to provide:

- `FlutterMessageBridge.SendMessageToFlutter(string)` and the `UnityReady` event.
- `MenuManager.SetUserDataFromFlutter(string)` and `SetFriendsFromFlutter(string)`; the GameObject named `PlayerInfoManager` must expose `OnInviteReceived(string)`.
- `PlayerInfoManager.SetPlayerInfoFromFlutter(string)` and `SetPlayerPointsFromFlutter(string)` on the GameObject named `PlayerInfoManager`.
- `GameManager.ConfirmGameStartFromFlutter(string)` on the GameObject named `GameManager`.
- Unity events `EntryPointsRequested`, `PlayerWon`, `PlayerLost`, and `EntryPointsRefundRequested`, with a stable `matchId` for each match.
- Set `gameId` before sending match events. Flutter routes registered Unity game IDs through the shared bridge. Current IDs are `lara_card`, `ludo_royal`, `royal_snake`, `xo_royal`, `royal_backgammon`, `domino_royal`, `royal_war`, `royal_mahjong`, `royal_pool`, and `royal_fruit`. `royal_quest` is an independent Flutter game and must not be opened through Unity.
- For Royal Snake's "play with a friend" button, call `GameManager.OpenUnityFriendsPicker()`. Flutter closes the Unity activity temporarily and displays the app's Firestore friends list. After the user selects a friend, Flutter reopens Unity and invokes `GameManager.RequestGameInviteFromUnity` with `{"receiverId":"friendUid"}`. Unity then creates the Photon room and Flutter creates a `gameInvites` record tagged with the active game ID. `UnityMultiGameBridge.Instance.friends` remains available to Unity UIs that need an in-game friend list.
- Forward accepted room data to `PlayerInfoManager.OnInviteReceived` with `roomId`, `inviteId`, `entryPoints`, `winReward`, and `gameId`. The receiver joins through Photon; Flutter marks the invite joined or failed from the resulting room callback. The Flutter invite page handles accept and reject.
- Royal Snake entry and reward values come from `system_settings/royal_snake`; its callable ignores client reward claims. Other registered Unity games use their `UnityGameRegistry` entry and idempotent user match records for point updates.

No UnityEvent hookup or new receiver component is required by the Flutter side. The Flutter app listens on its existing `com.royaldoor.unity` native MethodChannel; it does not use `flutter_unity_widget`, which is not an active dependency in this repository. The checked-in `unity_scripts` folder is not the full Unity project, so confirm these APIs in the Unity project/build being shipped.

## Firebase

- Requires Node.js 22 (see `functions/package.json`). Run the Cloud Function build and isolated rules tests from the repository root:

	```powershell
	cd functions
	npm test
	cd ..
	```

- Set the canonical values in the Firestore document `system_settings/royal_snake`: `entryPoints` and `winRewardPoints`. The server defaults to 100 entry points and 200 win-reward points; configure production values to match Royal Snake before launch. Unity's requested amount must match `entryPoints`, and any client-provided reward amount is ignored.
- Deploy the callable from the repository root:

	```powershell
	firebase deploy --only functions:processRoyalSnakeMatch
	```

- The callable enforces App Check. Release Flutter builds already activate Play Integrity/App Attest; verify the Firebase App Check registrations and debug-token setup for development builds.

The Android app currently imports `unitysnake/unityLibrary` and declares `UnityPlayerActivity`; this integration uses that existing export and the `com.royaldoor.unity` MethodChannel. No `flutter_unity_widget` package is required.
# Royal Loyalty Wallet Operations

## Admin Wallet

Open **Royal Court > App Economy > Royal Loyalty Wallet**. Select either loyalty gems or loyalty dinar, choose charge or deduction, enter a whole-number amount, and confirm. The server validates the administrator, updates the selected loyalty balance in a transaction, and writes an audit record. The user list refreshes from Firestore after the operation.

This wallet changes only `loyaltyGems` or `loyaltyDinarBalance`; it does not change `points` or `stars`.

## AdMob Reward Verification

Rewarded-ad tasks now wait for a signed AdMob server-side verification callback before crediting a reward. Configure the rewarded ad unit `ca-app-pub-1646604112484796/3748690193` in AdMob to call:

`https://us-central1-royaldoor86-e6489.cloudfunctions.net/adMobRewardSsv`

Deploy Functions before enabling the callback, then use the AdMob SSV test tool to verify the endpoint. Client-side reward callbacks only display a pending message and do not write balances.

## Wallet and Claim Security

Client writes to daily task and login claim ledgers are denied. User-created accounts start with zero loyalty, points, and stars balances. Users may spend their own points/stars, but credits and loyalty-wallet adjustments must come from trusted server operations.
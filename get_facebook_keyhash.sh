@echo off
REM Script to get Facebook Key Hash for Android
REM Run this in the android directory

cd android
keytool -exportcert -alias androiddebugkey -keystore %USERPROFILE%\.android\debug.keystore | openssl sha1 -binary | openssl base64

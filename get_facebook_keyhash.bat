@echo off
REM Script to get Facebook Key Hash for Android (Windows)
REM Make sure you have OpenSSL installed and in PATH
REM Default keystore password is: android

cd android
keytool -exportcert -alias androiddebugkey -keystore %USERPROFILE%\.android\debug.keystore | openssl sha1 -binary | openssl base64
pause

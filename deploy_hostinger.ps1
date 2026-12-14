# سكريبت نشر Hostinger - Hostinger Deployment Script
# هذا السكريبت يبخن تطبيق Flutter Web ويرفعه إلى Hostinger

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Hostinger Deployment Script" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# إعدادات النشر - قم بتعديلها حسب احتياجاتك
$hostingerHost = "your-hostinger-host.com"       # استبدل بمضيف Hostinger الخاص بك
$hostingerUser = "your-username"                 # استبدل باسم المستخدم
$hostingerPassword = "your-password"             # استبدل بكلمة المرور
$hostingerPath = "/public_html"                  # المسار على السيرفر
$localBuildPath = "build\web"                    # مسار البناء المحلي

# التحقق من تثبيت Flutter
Write-Host "Checking Flutter installation..." -ForegroundColor Yellow
$flutterCheck = flutter --version 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter not found. Please install it first." -ForegroundColor Red
    exit 1
}
Write-Host "Flutter version: $flutterCheck" -ForegroundColor Green
Write-Host ""

# تنظيف البناء السابق
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Cleaning previous build..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter clean
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Clean completed successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Clean failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# الحصول على الاعتمادات
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Getting dependencies..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Dependencies retrieved successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Dependencies retrieval failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# بناء تطبيق Web
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Building Flutter Web..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter build web --release
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Flutter Web built successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Flutter Web build failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# التحقق من وجود مجلد البناء
if (-not (Test-Path $localBuildPath)) {
    Write-Host "✗ Build directory not found: $localBuildPath" -ForegroundColor Red
    exit 1
}

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Uploading to Hostinger..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

# إنشاء ملف تكوين WinSCP للنشر الآمن
$winscpScript = @"
option batch abort
option confirm off

open sftp://$hostingerUser:$hostingerPassword@$hostingerHost
cd $hostingerPath
rm -rf *
lcd $localBuildPath
put -r *
close
exit
"@

# حفظ السكريبت مؤقتاً
$scriptPath = "$env:TEMP\winscp_script.txt"
$winscpScript | Out-File -FilePath $scriptPath -Encoding UTF8

# التحقق من تثبيت WinSCP
$winscpCheck = Get-Command "WinSCP.exe" -ErrorAction SilentlyContinue
if (-not $winscpCheck) {
    Write-Host "WinSCP not found. Please install it first:" -ForegroundColor Yellow
    Write-Host "https://winscp.net/eng/download.php" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Alternative: Upload files manually via File Manager or FTP client" -ForegroundColor Yellow
    Write-Host "Build location: $localBuildPath" -ForegroundColor Yellow
    exit 1
}

# تنفيذ النشر عبر WinSCP
Write-Host "Using WinSCP to upload files..." -ForegroundColor Yellow
& $winscpCheck.Source /script=$scriptPath
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Files uploaded successfully to Hostinger" -ForegroundColor Green
} else {
    Write-Host "✗ File upload failed" -ForegroundColor Red
    Write-Host "Please upload manually via File Manager or FTP client" -ForegroundColor Yellow
    Write-Host "Build location: $localBuildPath" -ForegroundColor Yellow
    exit 1
}

# تنظيف الملف المؤقت
Remove-Item $scriptPath -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Hostinger Deployment Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Your Flutter Web app has been deployed to:" -ForegroundColor Green
Write-Host "  https://$hostingerHost" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Open your website in a browser" -ForegroundColor White
Write-Host "  2. Test all features and functionality" -ForegroundColor White
Write-Host "  3. Check console for any errors" -ForegroundColor White
Write-Host ""

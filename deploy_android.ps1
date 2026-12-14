# سكريبت بناء تطبيق Android - Android Build Script
# هذا السكريبت يبني تطبيق Android (APK و AAB)

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Android Build Script" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# التحقق من Flutter
Write-Host "Checking Flutter installation..." -ForegroundColor Yellow
$flutterCheck = flutter --version 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter not found. Please install it first." -ForegroundColor Red
    exit 1
}
Write-Host "Flutter version check passed" -ForegroundColor Green
Write-Host ""

# تنظيف المشروع
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Cleaning project..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter clean
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Project cleaned" -ForegroundColor Green
} else {
    Write-Host "✗ Clean failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# تحميل الاعتماديات
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Getting dependencies..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Dependencies installed" -ForegroundColor Green
} else {
    Write-Host "✗ Dependencies installation failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# بناء APK للإصدار
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Building Release APK..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter build apk --release
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Release APK built successfully" -ForegroundColor Green
    Write-Host "Location: build/app/outputs/flutter-apk/app-release.apk" -ForegroundColor Yellow
} else {
    Write-Host "✗ APK build failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# بناء AAB للـ Google Play
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Building Release AAB (for Google Play)..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter build appbundle --release
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Release AAB built successfully" -ForegroundColor Green
    Write-Host "Location: build/app/outputs/bundle/release/app-release.aab" -ForegroundColor Yellow
} else {
    Write-Host "✗ AAB build failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Android Build Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Build artifacts:" -ForegroundColor Green
Write-Host "  APK: build/app/outputs/flutter-apk/app-release.apk" -ForegroundColor Yellow
Write-Host "  AAB: build/app/outputs/bundle/release/app-release.aab" -ForegroundColor Yellow
Write-Host ""

# سكريبت بناء تطبيق iOS - iOS Build Script
# هذا السكريبت يبني تطبيق iOS (IPA)

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   iOS Build Script" -ForegroundColor Cyan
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

# التحقق من CocoaPods
Write-Host "Checking CocoaPods installation..." -ForegroundColor Yellow
$cocoapodsCheck = pod --version 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "CocoaPods not found. Please install it first." -ForegroundColor Red
    Write-Host "sudo gem install cocoapods" -ForegroundColor Yellow
    exit 1
}
Write-Host "CocoaPods version: $cocoapodsCheck" -ForegroundColor Green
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

# تثبيت CocoaPods
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Installing CocoaPods..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
cd ios
pod install
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ CocoaPods installed" -ForegroundColor Green
} else {
    Write-Host "✗ CocoaPods installation failed" -ForegroundColor Red
    cd ..
    exit 1
}
cd ..
Write-Host ""

# بناء iOS
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Building iOS Release..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter build ios --release
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ iOS built successfully" -ForegroundColor Green
    Write-Host "Note: Open ios/Runner.xcworkspace in Xcode to archive and export IPA" -ForegroundColor Yellow
} else {
    Write-Host "✗ iOS build failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   iOS Build Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Green
Write-Host "  1. Open ios/Runner.xcworkspace in Xcode" -ForegroundColor Yellow
Write-Host "  2. Select Product > Archive" -ForegroundColor Yellow
Write-Host "  3. Export IPA for App Store or Ad Hoc distribution" -ForegroundColor Yellow
Write-Host ""

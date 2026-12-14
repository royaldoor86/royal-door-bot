# سكريبت نشر Firebase - Firebase Deployment Script
# هذا السكريبت ينشر قواعد Firestore والفهارس والـ Cloud Functions

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Firebase Deployment Script" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# التحقق من تثبيت Firebase CLI
Write-Host "Checking Firebase CLI installation..." -ForegroundColor Yellow
$firebaseCheck = firebase --version 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "Firebase CLI not found. Please install it first:" -ForegroundColor Red
    Write-Host "npm install -g firebase-tools" -ForegroundColor Yellow
    exit 1
}
Write-Host "Firebase CLI version: $firebaseCheck" -ForegroundColor Green
Write-Host ""

# تسجيل الدخول إلى Firebase
Write-Host "Checking Firebase login status..." -ForegroundColor Yellow
$loginCheck = firebase login:list 2>&1
if ($LASTEXITCODE -ne 0 -or $loginCheck -match "No authorized accounts") {
    Write-Host "Please login to Firebase:" -ForegroundColor Yellow
    firebase login
}
Write-Host "Firebase login confirmed" -ForegroundColor Green
Write-Host ""

# بناء تطبيق Flutter Web
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Building Flutter Web..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
flutter build web --release
if ($LASTEXITCODE -ne 0) {
    Write-Host "✗ Flutter Web build failed" -ForegroundColor Red
    exit 1
}
Write-Host "✓ Flutter Web built successfully" -ForegroundColor Green
Write-Host ""

# نشر Firebase Hosting
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Deploying Firebase Hosting..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
# تحديد الموقع بشكل صريح لتجنب الاعتماد على الـ default hosting site
$siteId = "royaldoor86-e6489"
$projectId = "royaldoor86-e6489"
firebase deploy --only hosting --project $projectId --site $siteId
if ($LASTEXITCODE -ne 0) {
    Write-Host "✗ Firebase Hosting deployment failed" -ForegroundColor Red
    exit 1
}
Write-Host "✓ Firebase Hosting deployed successfully" -ForegroundColor Green
Write-Host ""

# نشر Firestore Rules
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Deploying Firestore Rules..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
firebase deploy --only firestore:rules
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Firestore Rules deployed successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Firestore Rules deployment failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# نشر Firestore Indexes
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Deploying Firestore Indexes..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
firebase deploy --only firestore:indexes
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Firestore Indexes deployed successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Firestore Indexes deployment failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

# بناء Cloud Functions
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Building Cloud Functions..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
cd functions
npm run build
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Cloud Functions built successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Cloud Functions build failed" -ForegroundColor Red
    cd ..
    exit 1
}
cd ..
Write-Host ""

# نشر Cloud Functions
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Deploying Cloud Functions..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
firebase deploy --only functions
if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Cloud Functions deployed successfully" -ForegroundColor Green
} else {
    Write-Host "✗ Cloud Functions deployment failed" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Firebase Deployment Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "All Firebase components deployed successfully:" -ForegroundColor Green
Write-Host "  ✓ Firestore Rules" -ForegroundColor Green
Write-Host "  ✓ Firestore Indexes" -ForegroundColor Green
Write-Host "  ✓ Cloud Functions" -ForegroundColor Green
Write-Host ""

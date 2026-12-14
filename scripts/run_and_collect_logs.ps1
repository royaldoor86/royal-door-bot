# Run Flutter checks and collect logs (PowerShell)
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location "$scriptDir\.."
$logs = Join-Path $PWD 'logs'
if (-not (Test-Path $logs)) { New-Item -ItemType Directory -Path $logs | Out-Null }
Write-Output "Repository: $PWD"
Write-Output "Logging to: $logs"

Write-Output "--- Flutter Version ---"
flutter --version 2>&1 | Tee-Object -FilePath (Join-Path $logs 'flutter_version.txt')

Write-Output "--- Flutter Doctor ---"
flutter doctor -v 2>&1 | Tee-Object -FilePath (Join-Path $logs 'flutter_doctor.txt')

Write-Output "--- Flutter Devices ---"
flutter devices 2>&1 | Tee-Object -FilePath (Join-Path $logs 'flutter_devices.txt')

$timestamp = (Get-Date -Format 'yyyyMMdd_HHmmss')
$runLog = Join-Path $logs "flutter_run_$timestamp.log"
Write-Output "--- Running flutter run -v (output -> $runLog) ---"
flutter run -v -d all 2>&1 | Tee-Object -FilePath $runLog

Write-Output "Done. Upload or paste the file $runLog when ready."
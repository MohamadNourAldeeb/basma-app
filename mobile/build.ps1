# Builds the signed Android APK and the Windows release of Basma.
# Run from the mobile/ folder in PowerShell:  .\build.ps1
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Test-Path "android\key.properties")) { throw "android\key.properties is missing (release signing key)." }

flutter pub get
flutter test

flutter build apk --release --obfuscate --split-debug-info=build\symbols
flutter build windows --release --obfuscate --split-debug-info=build\symbols-win

$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*(.+)$').Matches[0].Groups[1].Value.Trim()
$out = "dist\basma-$($version -replace '\+','-build')"
New-Item -ItemType Directory -Force -Path $out | Out-Null
Copy-Item build\app\outputs\flutter-apk\app-release.apk "$out\basma-$version.apk".Replace('+','-')
Compress-Archive -Force -Path build\windows\x64\runner\Release\* -DestinationPath "$out\basma-windows.zip"
Write-Host "Done: $out"

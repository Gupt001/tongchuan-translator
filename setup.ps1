# Generate the Android/iOS platform folders, add mic/network permissions,
# then (with -Build) build a release APK.
# Usage:  powershell -ExecutionPolicy Bypass -File setup.ps1 -Build
param([switch]$Build)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# Mirrors for mainland China
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'

function Read-Text($path) { [IO.File]::ReadAllText((Resolve-Path $path)) }
function Save-Text($path, $text) {
    [IO.File]::WriteAllText((Resolve-Path $path), $text, (New-Object Text.UTF8Encoding $false))
}

# App name "中泰翻译" as XML character references (keeps this script ASCII-only)
$appName = '&#x4E2D;&#x6CF0;&#x7FFB;&#x8BD1;'
# "用于实时语音翻译"
$micText = '&#x7528;&#x4E8E;&#x5B9E;&#x65F6;&#x8BED;&#x97F3;&#x7FFB;&#x8BD1;'

if (-not (Test-Path 'android')) {
    flutter create --project-name zh_th_translator --org com.zhongtai --platforms android,ios .
    if ($LASTEXITCODE -ne 0) { throw 'flutter create failed' }
}

# ---- Android: permissions + app name ----
$m = 'android/app/src/main/AndroidManifest.xml'
$c = Read-Text $m
if ($c -notmatch 'RECORD_AUDIO') {
    $perm = "<uses-permission android:name=`"android.permission.INTERNET`" />`n" +
            "    <uses-permission android:name=`"android.permission.RECORD_AUDIO`" />`n" +
            "    <application"
    $c = ([regex]'<application').Replace($c, $perm, 1)
}
$c = [regex]::Replace($c, 'android:label="[^"]*"', "android:label=`"$appName`"")
Save-Text $m $c

# ---- iOS: microphone usage text + display name ----
$p = 'ios/Runner/Info.plist'
if (Test-Path $p) {
    $c = Read-Text $p
    if ($c -notmatch 'NSMicrophoneUsageDescription') {
        $c = ([regex]'</dict>\s*</plist>').Replace($c,
            "`t<key>NSMicrophoneUsageDescription</key>`n`t<string>$micText</string>`n</dict>`n</plist>", 1)
    }
    $c = [regex]::Replace($c, '(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)', "`${1}$appName`${2}")
    Save-Text $p $c
}

flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }

if ($Build) {
    flutter build apk --release
    if ($LASTEXITCODE -ne 0) { throw 'flutter build apk failed' }
    Write-Host ''
    Write-Host 'APK: build\app\outputs\flutter-apk\app-release.apk'
}

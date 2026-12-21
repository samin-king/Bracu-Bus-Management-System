$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$root = (Get-Location).Path
$tls = Join-Path $root '.local/android-https'
$sdkLine = Get-Content flutter_app/android/local.properties | Where-Object { $_ -like 'flutter.sdk=*' }
$flutter = Join-Path ($sdkLine.Substring(12).Replace('\\','\')) 'bin/flutter.bat'
if (!(Test-Path "$tls/key.pem") -or !(Test-Path "$tls/cert.pem")) {
    throw 'Generate the USB test certificate and key first. See docs/android-usb-test.md.'
}
$cert = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$tls/cert.pem"))
$build = Join-Path $root ('.local/usb-' + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Path $build | Out-Null
# Build in a separate directory so Flutter and Gradle cannot update tracked sources.
$paths = git ls-files --cached --others --exclude-standard -- flutter_app flutter_student flutter_member4
if ($LASTEXITCODE) { throw 'Could not enumerate Flutter sources.' }
foreach ($path in $paths) {
    $dest = Join-Path $build $path
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
    Copy-Item -LiteralPath $path -Destination $dest
}
Set-Location "$build/flutter_app"
& $flutter pub get --offline
if ($LASTEXITCODE) { throw 'Flutter dependency resolution failed.' }
Add-Content -LiteralPath android/gradle.properties -Value "`nusbDeviceTest=true`nauthFrontendHost=127.0.0.1" -Encoding Ascii
& $flutter build apk --debug --no-pub --target lib/device_test.dart --dart-define=AUTH_API_ORIGIN=https://127.0.0.1:9443 --dart-define=AUTH_FRONTEND_ORIGIN=https://127.0.0.1:9443 "--dart-define=DEVICE_TEST_CERT=$cert"
if ($LASTEXITCODE) { throw 'APK compilation failed.' }
$meta = Get-Content build/app/outputs/apk/debug/output-metadata.json -Raw | ConvertFrom-Json
if ($meta.applicationId -ne 'edu.bracu.bracu_transport.usbtest') { throw 'Unexpected test application ID.' }
Write-Output "$build/flutter_app/build/app/outputs/flutter-apk/app-debug.apk"

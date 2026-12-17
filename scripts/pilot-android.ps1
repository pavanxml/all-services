[CmdletBinding()]
param(
  [ValidateSet('customer','partner','employee','admin-mobile')]
  [string[]]$Applications = @('customer','partner','employee','admin-mobile'),
  [Parameter(Mandatory=$true)][int]$BuildNumber,
  [string]$Version='1.1.0',
  [switch]$UseExistingBuild,
  [switch]$Upload,
  [string]$Device
)
$ErrorActionPreference='Stop'
$project='onecare-pavanxml-pilot'
$api='https://onecare-pavanxml-api.onrender.com'
$ids=@{
  'customer'='1:121083533770:android:77f053bf068062d2dcd733'
  'partner'='1:121083533770:android:6e2b7f225f38e2f0dcd733'
  'employee'='1:121083533770:android:5f83f313b06ee374dcd733'
  'admin-mobile'='1:121083533770:android:ca1d52bc6345efb3dcd733'
}
$root=Split-Path -Parent $PSScriptRoot
$sdk=$env:ANDROID_HOME
if(!$sdk){$sdk=Join-Path $env:LOCALAPPDATA 'Android\Sdk'}
$buildTools=Get-ChildItem -Path "$sdk\build-tools\*\aapt.exe" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$buildTools) {throw 'Install Android build tools'}
$health=Invoke-RestMethod "$api/v1/health" -TimeoutSec 110 -MaximumRedirection 0
$caps=Invoke-RestMethod "$api/v1/capabilities" -TimeoutSec 60 -MaximumRedirection 0
if ($health.api -ne 'onecare' -or $health.status -ne 'ok' -or !$caps.authenticator -or !$caps.tracking -or $caps.sms -or $caps.paymentMode -notin 'disabled','razorpay_test'){throw 'Unexpected pilot configuration'}
if ($Upload) {
  $apps=firebase.cmd apps:list ANDROID --project $project --json --non-interactive | ConvertFrom-Json
  if($LASTEXITCODE -or !$apps.result){throw 'Could not verify Firebase registration'}
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach($target in $Applications){
  $role=$target.Replace('-mobile','')
  $package="in.onecare.onecare_$role"
  $folder=Join-Path $root "apps/$target"
  $apk=Join-Path $folder 'build/app/outputs/flutter-apk/app-debug.apk'
  if(!$UseExistingBuild){
    if((Get-PSDrive -Name (Get-Item $folder).PSDrive.Name).Free -lt 1600MB){throw 'Low disk space'}
    Push-Location $folder
    try {
      flutter build apk --debug --no-pub --target-platform android-arm64 "--build-number=$BuildNumber" "--build-name=$Version" "--dart-define=ONECARE_API_URL=$api"
      if($LASTEXITCODE){throw "Build failed for $target"}
    } finally { Pop-Location }
  }
  $info=(& $buildTools.FullName dump badging $apk) -join "`n"
  if ($LASTEXITCODE -or !$info.Contains("package: name='$package' versionCode='$BuildNumber' versionName='$Version'") -or !$info.Contains("native-code: 'arm64-v8a'")){
    throw "Wrong package, architecture or version for $target"
  }
  $archive=[IO.Compression.ZipFile]::OpenRead($apk)
  try {
    $kernel=$archive.GetEntry('assets/flutter_assets/kernel_blob.bin')
    if(!$kernel){throw 'Expected a Flutter pilot debug APK'}
    $reader=[IO.StreamReader]::new($kernel.Open(),[Text.Encoding]::ASCII)
    try{if(!$reader.ReadToEnd().Contains($api)){throw 'Hosted origin absent from APK'}}finally{$reader.Dispose()}
  }finally{$archive.Dispose()}
  & (Join-Path $buildTools.DirectoryName 'apksigner.bat') verify $apk
  if($LASTEXITCODE){throw 'Invalid APK signature'}
  Write-Host "$package $Version ($BuildNumber) hosted APK verified" (Get-FileHash $apk).Hash
  if ($Upload) {
    $registered=$apps.result | Where-Object {$_.appId -eq $ids[$target] -and $_.state -eq 'ACTIVE' -and $_.displayName -eq "ONECARE $role"}
    if(!$registered){throw "Firebase app mismatch for $target"}
    $report=firebase.cmd appdistribution:distribute $apk --app $ids[$target] --project $project --non-interactive --release-notes "ONECARE Android ARM64 pilot $Version ($BuildNumber). Services, Shop, Food and automatic visit routes. Sample catalogues only. No real payments or deliveries." --json
    if($LASTEXITCODE){throw "Distribution failed for $target"}
    $result=$report | ConvertFrom-Json
    if($result.status -ne 'success'){throw "Distribution unconfirmed for $target"}
    Write-Host "Firebase accepted $target" $result.result.name
  }
  if($Device){
    $adb=Join-Path $sdk 'platform-tools/adb.exe'
    $output= & $adb -s $Device install -r $apk
    if ($LASTEXITCODE -or !($output -match 'Success')){throw "Install failed for $target. Check device prompts."}
    $installed= & $adb -s $Device shell dumpsys package $package
    if(!($installed -match "versionCode=$BuildNumber ") -or !($installed -match ("versionName=" + [regex]::Escape($Version) + '\s*$'))){throw 'Installed version mismatch'}
    Write-Host "Android verified $package ($BuildNumber)"
  }
}

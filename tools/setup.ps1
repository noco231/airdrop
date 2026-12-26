$ErrorActionPreference="Stop"
$env:Path="C:\src\flutter\bin;"+$env:Path
$env:CI="true"
$env:ANDROID_HOME="$env:LOCALAPPDATA\Android\Sdk"
while(!(Test-Path android\app\build.gradle.kts)){Start-Sleep 2}
& "$PSScriptRoot\sign.ps1"
& "$PSScriptRoot\icon.ps1"
$f="android\app\build.gradle.kts"
$t=Get-Content $f -Raw
if(!$t.Contains("release.p12")){
$t=$t.Replace('minSdk = flutter.minSdkVersion','minSdk = 24').Replace('signingConfigs.getByName("debug")','signingConfigs.getByName("localRelease")').Replace('    buildTypes {',@'
    signingConfigs {
        create("localRelease") {
            val dir = File(System.getProperty("user.home"), ".airdrop-connect")
            storeFile = File(dir, "release.p12")
            storePassword = File(dir, "password").readText().trim()
            keyAlias = "airconnect"
            keyPassword = storePassword
        }
    }
    buildTypes {
'@)
[IO.File]::WriteAllText("$pwd\$f",$t)
}
Set-Location android
& .\gradlew.bat :app:dependencies --configuration releaseRuntimeClasspath --console=plain *> ..\gradle.log

param([ValidateSet("deps","windows","apk","check","analyze","pack")][string]$mode)
$env:Path="C:\src\flutter\bin;"+$env:Path
$env:CI="true"
$env:ANDROID_HOME="$env:LOCALAPPDATA\Android\Sdk"
if($mode -eq "deps"){
 flutter.bat pub get *> deps.log
 $plugins=(Get-Content .flutter-plugins-dependencies -Raw | ConvertFrom-Json).plugins.windows
 $root="$pwd\windows\flutter\ephemeral\.plugin_symlinks"
 New-Item -ItemType Directory -Force $root | Out-Null
 foreach($plug in $plugins){
 $dest=Join-Path $root $plug.name
 if(!(Test-Path $dest)){New-Item -ItemType Junction -Path $dest -Target ($plug.path.Replace('\\','\').TrimEnd('\'))}
 }
 flutter.bat pub get --offline *> deps2.log
}elseif($mode -eq "check"){
 & C:\src\flutter\bin\cache\dart-sdk\bin\dart.exe tools\check.dart
}elseif($mode -eq "analyze"){
 dart.bat format lib tools\check.dart
 flutter.bat analyze --no-pub *> analyze.log
}elseif($mode -eq "pack"){
 New-Item -ItemType Directory -Force runtime | Out-Null
 $crt=Get-ChildItem "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT" -Directory | Select-Object -Last 1
 Copy-Item "$($crt.FullName)\*.dll" runtime
 & "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" setup.iss
}else{
 flutter.bat build $mode --no-pub --release *> "$mode.log"
}
exit $LASTEXITCODE

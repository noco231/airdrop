$dir="$env:USERPROFILE\.airdrop-connect"
New-Item -ItemType Directory -Force $dir | Out-Null
if(!(Test-Path "$dir\release.p12")){
 $pass=[Guid]::NewGuid().ToString('N')
 $pass | Set-Content "$dir\password" -Encoding ascii
 & keytool.exe -genkeypair -storetype PKCS12 -keystore "$dir\release.p12" -storepass $pass -keypass $pass -alias airconnect -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=AirDrop Connect"
}

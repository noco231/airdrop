@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
set "GH=%~dp0..\build\ios-validation\gh.exe"
if not exist "%GH%" set "GH=gh.exe"
set "REPO=dimab24340-stack/AirDropConnect-iPhone"
set "RUN=51619155455"
"%GH%" auth status --hostname github.com >nul 2>&1
if errorlevel 1 (
  "%GH%" auth login --hostname github.com --web --git-protocol https --scopes workflow
  if errorlevel 1 goto failed
)
if exist "AirDropConnect.ipa" goto ready
"%GH%" run view %RUN% -R %REPO% --json conclusion --jq .conclusion | findstr /x "success" >nul
if not errorlevel 1 goto download
echo После снятия ограничения GitHub будет повторена сборка на macOS.
echo Убедитесь, что у вас остался бесплатный лимит GitHub Actions.
choice /C YN /M "Запустить сборку?"
if errorlevel 2 exit /b
"%GH%" run rerun %RUN% -R %REPO%
if errorlevel 1 goto failed
timeout /t 8 /nobreak >nul
"%GH%" run watch %RUN% -R %REPO% --exit-status --interval 15 --compact
if errorlevel 1 goto failed
:download
"%GH%" run download %RUN% -R %REPO% -n AirDropConnect-Sideloadly -D "%CD%"
if errorlevel 1 goto failed
if not exist "AirDropConnect.ipa" goto failed
:ready
echo Готово. Перетащите AirDropConnect.ipa в Sideloadly.
explorer.exe /select,"%CD%\AirDropConnect.ipa"
pause
exit /b 0
:failed
echo Сборка или скачивание не завершились. Проверьте статус на GitHub.
echo https://github.com/%REPO%/actions/runs/%RUN%
pause
exit /b 1

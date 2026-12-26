<p align="center">
  <img src="banner.png" width="100%" alt="AirDrop Connect">
</p>

<p align="center">
  <img src="logo.png" width="50%" alt="AirDrop Connect">
</p>

# AirDrop Connect 1.1

## File Transfer Between Windows and Android

Install the update on both devices. Connect them to the same local network and open the application. Port 47832 is used for device discovery and file transfers over UDP and TCP.

If the devices cannot discover each other, check your router's client isolation settings and ensure the application is allowed to access private networks in Windows. You can also select "By IP" or scan the computer's QR code using your phone.

When connecting for the first time, verify the codes displayed on both devices. Trusted senders can save files without additional confirmation. Trusted devices can be removed in Settings. Do not open files from unknown senders.

"Photos" opens the image picker. "Text" allows you to include a message with your transfer. Select a recipient and press "Send". Text can be selected or copied.

When you click a file, Windows reveals it in File Explorer, while Android opens it using an installed application. In the transfer history, the ⓘ button displays the file path and SHA-256 hash.

By default, Android files are stored in the application's private storage. To save files to a shared folder, select it in Settings. This feature and the built-in file manager require access to all files. This permission is not required when selecting photos from the system gallery.

Save important files to a shared folder before uninstalling the application. The default shared folder on Windows is Downloads/AirDrop Connect in the user's profile.

To transfer files in the background, minimize the application without closing it completely. On Android, background operation depends on battery optimization restrictions.

If a transfer is interrupted, select the same file and recipient again. The application will resume from the saved offset if the filename and SHA-256 hash match.

## Source Code

The project was built on Windows x64 using:

- Flutter 3.50.3
- Android SDK 36
- Visual Studio Build Tools 2022
- Inno Setup 6

The tools/build.ps1 script supports the following commands: deps, check, windows, apk, and pack.

The tools/sign.ps1 script generates a signing key only if one does not already exist.

Updating an existing Android installation requires the original signing key stored in the .airdrop-connect directory within the user's profile.

The signing key is not included in the archive.

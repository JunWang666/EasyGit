# Release builds

- Every Windows release must build both `dist\EasyGit-<version>-setup.exe` and the main application package `dist\EasyGit-<version>-x64.msix`; do not stop after building the installer.
- Before packaging the main MSIX, run `windows\shell_extension\package.ps1` so the bundled Explorer menu is signed. Then run `windows\installer\package_msix.ps1` and compile `windows\installer\easygit.iss` with Inno Setup.
- Keep `pubspec.yaml` and the installer's `AppVersion` at the same semantic version. Never include PFX private keys in release artifacts.
- `.github/workflows/desktop-build.yml` builds Linux, macOS and Windows releases and uploads their packages.

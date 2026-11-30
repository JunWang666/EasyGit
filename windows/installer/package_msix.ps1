# Packs and signs the main Windows application as an MSIX package.
#
#   flutter build windows --release
#   powershell -File windows\installer\package_msix.ps1 -Pfx cert.pfx -Password ****
param(
  [Parameter(Mandatory = $true)][string]$Pfx,
  [string]$Password = '',
  [string]$Publisher = '',
  [string]$Bundle = "$PSScriptRoot\..\..\build\windows\x64\runner\Release",
  [string]$OutputDir = "$PSScriptRoot\..\..\dist"
)
$ErrorActionPreference = 'Stop'

$versionMatch = [regex]::Match(
  (Get-Content "$PSScriptRoot\..\..\pubspec.yaml" -Raw),
  '(?m)^version:\s*(\d+\.\d+\.\d+)(?:\+\d+)?\s*$')
if (-not $versionMatch.Success) { throw 'Cannot read the semantic version from pubspec.yaml.' }
$version = $versionMatch.Groups[1].Value
$identityVersion = "$version.0"

$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\makeappx.exe" |
  Sort-Object FullName -Descending | Select-Object -First 1
if (-not $sdk) { throw 'makeappx.exe not found. Install the Windows 10/11 SDK.' }
$bin = $sdk.DirectoryName

$certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new(
  (Resolve-Path $Pfx).Path, $Password)
try {
  if (-not $Publisher) { $Publisher = $certificate.Subject }
} finally {
  $certificate.Dispose()
}
$publisherXml = [System.Security.SecurityElement]::Escape($Publisher)
$bundlePath = (Resolve-Path $Bundle).Path
$manifest = Join-Path $bundlePath 'AppxManifest.xml'
New-Item -ItemType Directory -Force $OutputDir | Out-Null
$msix = Join-Path $OutputDir "EasyGit-$version-x64.msix"

@'
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
         xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
         xmlns:uap10="http://schemas.microsoft.com/appx/manifest/uap/windows10/10"
         xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities"
         IgnorableNamespaces="uap10 rescap">
  <Identity Name="EasyGit" Publisher="__PUBLISHER__" Version="__VERSION__"
            ProcessorArchitecture="x64" />
  <Properties>
    <DisplayName>EasyGit</DisplayName>
    <PublisherDisplayName>EasyGit</PublisherDisplayName>
    <Logo>shell\logo.png</Logo>
  </Properties>
  <Resources><Resource Language="en-us" /></Resources>
  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.19041.0"
                        MaxVersionTested="10.0.26100.0" />
  </Dependencies>
  <Capabilities><rescap:Capability Name="runFullTrust" /></Capabilities>
  <Applications>
    <Application Id="EasyGit" Executable="easygit.exe"
                 uap10:TrustLevel="mediumIL" uap10:RuntimeBehavior="win32App">
      <uap:VisualElements AppListEntry="default" DisplayName="EasyGit"
                          Description="A cross-platform Git client"
                          BackgroundColor="transparent"
                          Square150x150Logo="shell\logo.png"
                          Square44x44Logo="shell\logo.png" />
    </Application>
  </Applications>
</Package>
'@.Replace('__PUBLISHER__', $publisherXml).Replace('__VERSION__', $identityVersion) |
  Set-Content $manifest -Encoding UTF8

try {
  & "$bin\makeappx.exe" pack /o /d $bundlePath /p $msix /nv
  if ($LASTEXITCODE) { throw "makeappx failed ($LASTEXITCODE)" }
  $sign = @('sign', '/fd', 'SHA256', '/f', $Pfx)
  if ($Password) { $sign += @('/p', $Password) }
  & "$bin\signtool.exe" @sign $msix
  if ($LASTEXITCODE) { throw "signtool failed ($LASTEXITCODE)" }
  Write-Host "Created $msix"
} finally {
  Remove-Item $manifest -Force -ErrorAction SilentlyContinue
}

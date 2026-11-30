param(
  [string]$Bundle = (Split-Path -Parent $PSScriptRoot),
  [switch]$Uninstall
)
$ErrorActionPreference = 'Stop'

$packageName = 'EasyGit.ExplorerMenu'
$certificatePath = Join-Path $PSScriptRoot "$packageName.cer"

function Invoke-ElevatedCertutil {
  param([string[]]$Arguments)
  $process = Start-Process -FilePath 'certutil.exe' -ArgumentList $Arguments `
    -Verb RunAs -Wait -PassThru -WindowStyle Hidden
  if ($process.ExitCode -ne 0) {
    throw "Could not update the signing certificate store (certutil exit code $($process.ExitCode))."
  }
}

if ($Uninstall) {
  Get-AppxPackage -Name $packageName | Remove-AppxPackage
  if (Test-Path $certificatePath) {
    $certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new(
      $certificatePath)
    try {
      $storePath = "Cert:\LocalMachine\TrustedPeople\$($certificate.Thumbprint)"
      if ($certificate.Subject -eq $certificate.Issuer -and (Test-Path $storePath)) {
        Invoke-ElevatedCertutil -Arguments @('-delstore', 'TrustedPeople', $certificate.Thumbprint)
      }
    } finally {
      $certificate.Dispose()
    }
  }
  return
}

$msix = Join-Path $PSScriptRoot "$packageName.msix"
if (-not (Test-Path $msix)) { throw "The context menu package is missing: $msix" }
if (-not (Test-Path $certificatePath)) {
  throw "The context menu signing certificate is missing: $certificatePath"
}

$certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new(
  $certificatePath)
try {
  if ($certificate.Subject -eq $certificate.Issuer) {
    $storePath = "Cert:\LocalMachine\TrustedPeople\$($certificate.Thumbprint)"
    if (-not (Test-Path $storePath)) {
      Invoke-ElevatedCertutil -Arguments @(
        '-addstore', '-f', 'TrustedPeople', ('"{0}"' -f $certificatePath))
    }
  }
} finally {
  $certificate.Dispose()
}

Add-AppxPackage -Path $msix -ExternalLocation $Bundle -ForceUpdateFromAnyVersion

param(
    [string]$PluginPath = 'C:\ProgramData\aviutl2\Plugin\SYNC_DriveScene\SYNC_DriveScene.auf2',
    [string]$ImageDirectory
)

# 本番 AUF2 を検査 EXE から読み込む。
$ErrorActionPreference = 'Stop'
$PluginPath = (Resolve-Path -LiteralPath $PluginPath).ProviderPath
if ($ImageDirectory) { $ImageDirectory = [IO.Path]::GetFullPath($ImageDirectory) }
$projectDirectory = Split-Path -Parent $PSScriptRoot
$outputDirectory = Join-Path $projectDirectory 'Win64\Verification'
$dcuDirectory = Join-Path $outputDirectory 'DCU'
New-Item -ItemType Directory -Path $dcuDirectory -Force | Out-Null
$compiler = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc64.exe'
$libraryDirectory = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\lib\Win64\release'
Push-Location $PSScriptRoot
try {
    & $compiler '--no-config' '-B' '-Q' '-TX.exe' '-NSSystem;Winapi;Vcl' `
        "-U$libraryDirectory;$libraryDirectory\JA" "-E$outputDirectory" "-NU$dcuDirectory" 'DriveScene_RenderTests.dpr'
    if ($LASTEXITCODE -ne 0) { throw 'DriveScene verification build failed.' }
    $arguments = @($PluginPath)
    if ($ImageDirectory) { $arguments += $ImageDirectory }
    & (Join-Path $outputDirectory 'DriveScene_RenderTests.exe') @arguments
    if ($LASTEXITCODE -ne 0) { throw 'Production AUF2 verification failed.' }
}
finally { Pop-Location }

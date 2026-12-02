param(
    [string]$SmartWarehouseExamplePath = '',
    [string]$ReferenceFmuExamplePath = ''
)

$ErrorActionPreference = 'Stop'

$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("lab-station-release-test-" + [Guid]::NewGuid().ToString('N'))
$distPath = Join-Path $testRoot 'dist'
$outputPath = Join-Path $distPath 'Lab-Station.zip'
$packageScript = Join-Path $PSScriptRoot 'package-release.ps1'
$expectedExecutables = @(
    'LabStation.exe',
    'LabStationPanel.exe',
    'WindowSpy.exe'
)

function Assert-Condition {
    param(
        [bool]$Condition,
        [string]$Message
    )

    if (-not $Condition) {
        throw $Message
    }
}

try {
    New-Item -ItemType Directory -Path $distPath -Force | Out-Null
    foreach ($name in $expectedExecutables) {
        Set-Content -LiteralPath (Join-Path $distPath $name) -Value "test-$name" -NoNewline
    }
    $distRemoteApp = Join-Path $distPath 'remote-app'
    New-Item -ItemType Directory -Path $distRemoteApp -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $distRemoteApp 'AppControl.exe') -Value 'test-AppControl.exe' -NoNewline

    $logoDir = Join-Path $distPath 'img'
    New-Item -ItemType Directory -Path $logoDir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $logoDir 'DecentraLabs.png') -Value 'test-logo' -NoNewline

    $runtimeDir = Join-Path $distPath 'fmu-executor-runtime\FMUExecutor'
    New-Item -ItemType Directory -Path (Join-Path $runtimeDir '_internal') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $runtimeDir 'FMUExecutor.exe') -Value 'test-FMUExecutor.exe' -NoNewline
    Set-Content -LiteralPath (Join-Path $runtimeDir '_internal\python312.dll') -Value 'test-python-runtime' -NoNewline

    if ([string]::IsNullOrWhiteSpace($SmartWarehouseExamplePath)) {
        $SmartWarehouseExamplePath = $env:FMU_EXECUTOR_SMART_WAREHOUSE_EXAMPLE_PATH
    }
    if ([string]::IsNullOrWhiteSpace($SmartWarehouseExamplePath)) {
        $SmartWarehouseExamplePath = Join-Path $PSScriptRoot '..\..\FMU-Executor\examples\smart-warehouse-cell'
    }
    if ([string]::IsNullOrWhiteSpace($ReferenceFmuExamplePath)) {
        $ReferenceFmuExamplePath = $env:FMU_EXECUTOR_REFERENCE_FMU_EXAMPLE_PATH
    }
    if ([string]::IsNullOrWhiteSpace($ReferenceFmuExamplePath)) {
        $ReferenceFmuExamplePath = Join-Path $PSScriptRoot '..\..\FMU-Executor\examples\reference-fmus'
    }

    & $packageScript `
        -DistPath $distPath `
        -OutputPath $outputPath `
        -SmartWarehouseExamplePath $SmartWarehouseExamplePath `
        -ReferenceFmuExamplePath $ReferenceFmuExamplePath
    Assert-Condition $? 'Release package script failed.'
    Assert-Condition (Test-Path -LiteralPath $outputPath) 'Release package ZIP was not created.'

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($outputPath)
    try {
        $entryNames = @($archive.Entries | ForEach-Object { $_.FullName -replace '\\', '/' })
        foreach ($name in $expectedExecutables) {
            Assert-Condition ($entryNames -contains "Lab Station/$name") "Missing packaged executable: $name"
            Assert-Condition (-not ($entryNames -contains $name)) "Executable leaked outside Lab Station/: $name"
        }
        Assert-Condition ($entryNames -contains 'Lab Station/remote-app/AppControl.exe') 'Missing packaged Remote App launcher.'
        Assert-Condition ($entryNames -contains 'Lab Station/camera/Manage-Camera.ps1') 'Missing packaged camera manager.'
        Assert-Condition ($entryNames -contains 'Lab Station/camera/README.md') 'Missing packaged camera guide.'
        Assert-Condition (-not ($entryNames -contains 'Lab Station/AppControl.exe')) 'AppControl leaked outside remote-app/.'
        Assert-Condition ($entryNames -contains 'Lab Station/img/DecentraLabs.png') 'Missing packaged logo.'
        Assert-Condition ($entryNames -contains 'Lab Station/fmu-executor/runtime/FMUExecutor.exe') 'Missing packaged standalone FMU Executor.'
        Assert-Condition ($entryNames -contains 'Lab Station/fmu-executor/runtime/_internal/python312.dll') 'Missing bundled Python runtime payload.'
        Assert-Condition ($entryNames -contains 'Lab Station/fmu-executor/SOURCE.lock.json') 'Missing FMU Executor source pin.'
        Assert-Condition ($entryNames -contains 'Lab Station/fmu-executor/VERSION') 'Missing FMU Executor version.'
        Assert-Condition (-not ($entryNames -contains 'Lab Station/fmu-executor/requirements.txt')) 'Release still requires a separate Python dependency installation.'
        Assert-Condition (-not ($entryNames -match '^Lab Station/fmu-executor/app/')) 'Python source was copied instead of the frozen runtime.'
    } finally {
        $archive.Dispose()
    }

    Write-Host 'Release package layout test passed.' -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}

[CmdletBinding()]
param(
    [string]$DistPath = (Join-Path $PSScriptRoot '..\dist'),
    [string]$OutputPath = '',
    [string]$SmartWarehouseExamplePath = '',
    [string]$ReferenceFmuExamplePath = ''
)

$ErrorActionPreference = 'Stop'

function Get-Sha256HexFromStream([System.IO.Stream]$Stream) {
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    try {
        $digest = $algorithm.ComputeHash($Stream)
        return ([System.BitConverter]::ToString($digest)).Replace('-', '').ToLowerInvariant()
    } finally {
        $algorithm.Dispose()
    }
}

$executableNames = @(
    'LabStation.exe',
    'LabStationPanel.exe',
    'WindowSpy.exe'
)

$distDirectory = (Resolve-Path -LiteralPath $DistPath).Path
$repositoryRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($SmartWarehouseExamplePath)) {
    $SmartWarehouseExamplePath = $env:FMU_EXECUTOR_SMART_WAREHOUSE_EXAMPLE_PATH
}
if ([string]::IsNullOrWhiteSpace($SmartWarehouseExamplePath)) {
    $SmartWarehouseExamplePath = Join-Path $repositoryRoot '..\FMU-Executor\examples\smart-warehouse-cell'
}
if (-not (Test-Path -LiteralPath $SmartWarehouseExamplePath -PathType Container)) {
    throw "Canonical Smart Warehouse example not found at '$SmartWarehouseExamplePath'. Pass -SmartWarehouseExamplePath from the FMU-Executor checkout."
}
$SmartWarehouseExamplePath = (Resolve-Path -LiteralPath $SmartWarehouseExamplePath).Path
if ([string]::IsNullOrWhiteSpace($ReferenceFmuExamplePath)) {
    $ReferenceFmuExamplePath = $env:FMU_EXECUTOR_REFERENCE_FMU_EXAMPLE_PATH
}
if ([string]::IsNullOrWhiteSpace($ReferenceFmuExamplePath)) {
    $ReferenceFmuExamplePath = Join-Path $repositoryRoot '..\FMU-Executor\examples\reference-fmus'
}
if (-not (Test-Path -LiteralPath $ReferenceFmuExamplePath -PathType Container)) {
    throw "Canonical reference FMUs not found at '$ReferenceFmuExamplePath'. Pass -ReferenceFmuExamplePath from the FMU-Executor checkout."
}
$ReferenceFmuExamplePath = (Resolve-Path -LiteralPath $ReferenceFmuExamplePath).Path
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $distDirectory 'Lab-Station.zip'
}

$outputDirectory = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outputDirectory)) {
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
}

$stagingRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("lab-station-package-" + [Guid]::NewGuid().ToString('N'))
$packageDirectory = Join-Path $stagingRoot 'Lab Station'

try {
    New-Item -ItemType Directory -Path $packageDirectory -Force | Out-Null

    foreach ($name in $executableNames) {
        $source = Join-Path $distDirectory $name
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Release executable not found: $source"
        }

        Copy-Item -LiteralPath $source -Destination (Join-Path $packageDirectory $name) -Force
    }

    $cameraDirectory = Join-Path $packageDirectory 'camera'
    New-Item -ItemType Directory -Path $cameraDirectory -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $repositoryRoot 'camera\Manage-Camera.ps1') -Destination $cameraDirectory
    Copy-Item -LiteralPath (Join-Path $repositoryRoot 'docs\usb-cameras.md') -Destination (Join-Path $cameraDirectory 'README.md')

    $appControlSource = Join-Path $distDirectory 'remote-app\AppControl.exe'
    if (-not (Test-Path -LiteralPath $appControlSource -PathType Leaf)) {
        throw "Release executable not found: $appControlSource"
    }
    $remoteAppDirectory = Join-Path $packageDirectory 'remote-app'
    New-Item -ItemType Directory -Path $remoteAppDirectory -Force | Out-Null
    Copy-Item -LiteralPath $appControlSource -Destination (Join-Path $remoteAppDirectory 'AppControl.exe') -Force

    $logoSource = Join-Path $distDirectory 'img\DecentraLabs.png'
    if (Test-Path -LiteralPath $logoSource -PathType Leaf) {
        $logoDirectory = Join-Path $packageDirectory 'img'
        New-Item -ItemType Directory -Path $logoDirectory -Force | Out-Null
        Copy-Item -LiteralPath $logoSource -Destination (Join-Path $logoDirectory 'DecentraLabs.png') -Force
    }

    # Ship the frozen runtime and its pin metadata. The upstream source checkout
    # is a build input, not a tracked copy in this repository.
    $fmuExecutorPackageDirectory = Join-Path $packageDirectory 'fmu-executor'
    New-Item -ItemType Directory -Path $fmuExecutorPackageDirectory -Force | Out-Null

    $fmuExecutorGuide = Join-Path $repositoryRoot 'docs\fmu-executor.md'
    if (-not (Test-Path -LiteralPath $fmuExecutorGuide -PathType Leaf)) {
        throw "FMU Executor on Windows guide not found: $fmuExecutorGuide"
    }
    $packagedGuidePath = Join-Path $fmuExecutorPackageDirectory 'README.md'
    $packagedGuide = Get-Content -LiteralPath $fmuExecutorGuide -Raw
    $packagedGuide = $packagedGuide.Replace('../fmu-executor/SOURCE.lock.json', 'SOURCE.lock.json')
    [System.IO.File]::WriteAllText(
        $packagedGuidePath,
        $packagedGuide,
        [System.Text.UTF8Encoding]::new($false)
    )

    $executorLockPath = Join-Path $repositoryRoot 'fmu-executor\SOURCE.lock.json'
    if (-not (Test-Path -LiteralPath $executorLockPath -PathType Leaf)) {
        throw "FMU Executor source lock not found: $executorLockPath"
    }
    $executorLock = Get-Content -LiteralPath $executorLockPath -Raw | ConvertFrom-Json
    if ($executorLock.schemaVersion -ne 1 -or
        $executorLock.repository -ne 'DecentraLabsCom/FMU-Executor' -or
        $executorLock.runtimeDownloads -ne $false -or
        $executorLock.version -notmatch '^\d+\.\d+\.\d+$' -or
        $executorLock.commit -notmatch '^[0-9a-fA-F]{40}$' -or
        $executorLock.sourceTree.format -ne 'git-ls-tree-manifest-v1' -or
        $executorLock.sourceTree.sha256 -notmatch '^[0-9a-fA-F]{64}$' -or
        $executorLock.runtimePayload.format -ne 'sha256-path-manifest-v1' -or
        $executorLock.runtimePayload.sha256 -notmatch '^[0-9a-fA-F]{64}$' -or
        $executorLock.containerImage.repository -ne 'ghcr.io/decentralabscom/fmu-executor' -or
        $executorLock.containerImage.digest -notmatch '^sha256:[0-9a-f]{64}$' -or
        $executorLock.containerImage.reference -ne "$($executorLock.containerImage.repository):$($executorLock.version)@$($executorLock.containerImage.digest)") {
        throw 'FMU Executor source lock is missing valid source identity or digest-pinned container metadata.'
    }
    Copy-Item -LiteralPath $executorLockPath -Destination (Join-Path $fmuExecutorPackageDirectory 'SOURCE.lock.json') -Force
    Set-Content -LiteralPath (Join-Path $fmuExecutorPackageDirectory 'VERSION') -Value $executorLock.version -NoNewline -Encoding Ascii

    $fmuExecutorBuildDirectory = Join-Path $distDirectory 'fmu-executor-runtime\FMUExecutor'
    $fmuExecutorExecutable = Join-Path $fmuExecutorBuildDirectory 'FMUExecutor.exe'
    if (-not (Test-Path -LiteralPath $fmuExecutorExecutable -PathType Leaf)) {
        throw "Standalone FMU Executor executable not found: $fmuExecutorExecutable"
    }

    $runtimePackageDirectory = Join-Path $fmuExecutorPackageDirectory 'runtime'
    New-Item -ItemType Directory -Path $runtimePackageDirectory -Force | Out-Null
    foreach ($item in Get-ChildItem -LiteralPath $fmuExecutorBuildDirectory -Force) {
        Copy-Item -LiteralPath $item.FullName -Destination $runtimePackageDirectory -Recurse -Force
    }
    $runtimePayloadFiles = @(
        Get-ChildItem -LiteralPath $runtimePackageDirectory -File -Recurse
    )
    if ($runtimePayloadFiles.Count -lt 2) {
        throw 'FMU Executor runtime bundle is incomplete; expected the executable and its private Python payload.'
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $demoFmuDirectory = Join-Path $fmuExecutorPackageDirectory 'fmu-data'
    New-Item -ItemType Directory -Path $demoFmuDirectory -Force | Out-Null

    # Include the six established reference FMUs for Windows x64 Stations.
    $referenceFmuBinaries = [ordered]@{
        'BinaryClockTest' = 'binaries/x86_64-windows/BinaryClockTest.dll'
        'BouncingBall' = 'binaries/win64/BouncingBall.dll'
        'Feedthrough' = 'binaries/win64/Feedthrough.dll'
        'Stair' = 'binaries/x86_64-windows/Stair.dll'
        'StateSpace' = 'binaries/x86_64-windows/StateSpace.dll'
        'VanDerPol' = 'binaries/x86_64-windows/VanDerPol.dll'
    }
    foreach ($modelName in $referenceFmuBinaries.Keys) {
        $referenceFmuSource = Join-Path $ReferenceFmuExamplePath "$modelName.fmu"
        if (-not (Test-Path -LiteralPath $referenceFmuSource -PathType Leaf)) {
            throw "Canonical reference FMU not found: $referenceFmuSource"
        }
        $referenceArchive = [System.IO.Compression.ZipFile]::OpenRead($referenceFmuSource)
        try {
            $referenceEntries = @($referenceArchive.Entries | ForEach-Object { $_.FullName -replace '\\', '/' })
            foreach ($requiredEntry in @('modelDescription.xml', $referenceFmuBinaries[$modelName])) {
                if ($referenceEntries -notcontains $requiredEntry) {
                    throw "Reference FMU '$modelName' is missing Windows x64 entry '$requiredEntry'."
                }
            }
        } finally {
            $referenceArchive.Dispose()
        }
        Copy-Item -LiteralPath $referenceFmuSource -Destination (Join-Path $demoFmuDirectory "$modelName.fmu") -Force
    }
    $referenceFmuLicense = Join-Path $ReferenceFmuExamplePath 'LICENSE.txt'
    if (-not (Test-Path -LiteralPath $referenceFmuLicense -PathType Leaf)) {
        throw "Reference FMU license not found: $referenceFmuLicense"
    }
    Copy-Item -LiteralPath $referenceFmuLicense -Destination (Join-Path $demoFmuDirectory 'Reference-FMUs.LICENSE.txt') -Force

    # Package the Smart Warehouse FMU with its GLB and Three.js app.
    $warehouseFmuSource = Join-Path $SmartWarehouseExamplePath 'SmartWarehouseCell.fmu'
    if (-not (Test-Path -LiteralPath $warehouseFmuSource -PathType Leaf)) {
        throw "Smart Warehouse demo FMU not found: $warehouseFmuSource"
    }
    $warehouseArchive = [System.IO.Compression.ZipFile]::OpenRead($warehouseFmuSource)
    try {
        $warehouseEntries = @($warehouseArchive.Entries | ForEach-Object { $_.FullName -replace '\\', '/' })
        foreach ($expectedEntry in @('modelDescription.xml', 'binaries/win64/SmartWarehouseCell.dll', 'resources/smart-warehouse-cell.glb')) {
            if ($warehouseEntries -notcontains $expectedEntry) {
                throw "Canonical Station demo FMU is missing Windows x64 entry '$expectedEntry'."
            }
        }
        if ($warehouseEntries -match '^binaries/(linux64|darwin64|win32)/') {
            throw 'Lab Station release requires the Windows x64 Smart Warehouse FMU.'
        }
    } finally {
        $warehouseArchive.Dispose()
    }
    $warehouseSceneSource = Join-Path $SmartWarehouseExamplePath 'smart-warehouse-cell.glb'
    $warehouseAppSource = Join-Path $SmartWarehouseExamplePath 'SmartWarehouseCell.webapp.zip'
    foreach ($source in @($warehouseSceneSource, $warehouseAppSource)) {
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Smart Warehouse demo asset not found: $source"
        }
    }

    $warehouseSceneFmuArchive = [System.IO.Compression.ZipFile]::OpenRead($warehouseFmuSource)
    $warehouseSceneArchiveStream = $null
    $warehouseSceneSourceStream = $null
    try {
        $warehouseSceneArchiveEntry = $warehouseSceneFmuArchive.Entries |
            Where-Object { ($_.FullName -replace '\\', '/') -eq 'resources/smart-warehouse-cell.glb' } |
            Select-Object -First 1
        if ($null -eq $warehouseSceneArchiveEntry) {
            throw 'Smart Warehouse FMU is missing its embedded GLB scene.'
        }
        $warehouseSceneArchiveStream = $warehouseSceneArchiveEntry.Open()
        $warehouseSceneSourceStream = [System.IO.File]::OpenRead($warehouseSceneSource)
        $embeddedSceneHash = Get-Sha256HexFromStream $warehouseSceneArchiveStream
        $standaloneSceneHash = Get-Sha256HexFromStream $warehouseSceneSourceStream
    } finally {
        if ($null -ne $warehouseSceneArchiveStream) { $warehouseSceneArchiveStream.Dispose() }
        if ($null -ne $warehouseSceneSourceStream) { $warehouseSceneSourceStream.Dispose() }
        $warehouseSceneFmuArchive.Dispose()
    }
    if ($embeddedSceneHash -ne $standaloneSceneHash) {
        throw 'Smart Warehouse standalone GLB differs from the scene embedded in its FMU.'
    }

    $warehouseAppArchive = [System.IO.Compression.ZipFile]::OpenRead($warehouseAppSource)
    try {
        $warehouseAppIndex = $warehouseAppArchive.GetEntry('index.html')
        $warehouseAppScript = $warehouseAppArchive.GetEntry('app.js')
        $warehouseAppSceneModule = $warehouseAppArchive.GetEntry('scene.js')
        if ($null -eq $warehouseAppIndex -or $null -eq $warehouseAppScript -or $null -eq $warehouseAppSceneModule) {
            throw 'Smart Warehouse Three.js app must contain root index.html, app.js and scene.js.'
        }
        if ($null -ne $warehouseAppArchive.GetEntry('warehouse.glb') -or $null -ne $warehouseAppArchive.GetEntry('vendor/GLTFLoader.js')) {
            throw 'Smart Warehouse Three.js app must build its own scene without bundling the GLB companion.'
        }
        $warehouseAppScriptStream = $warehouseAppScript.Open()
        try {
            $warehouseAppScriptReader = [System.IO.StreamReader]::new($warehouseAppScriptStream, [System.Text.Encoding]::UTF8, $true)
            try {
                $warehouseAppScriptText = $warehouseAppScriptReader.ReadToEnd()
            } finally {
                $warehouseAppScriptReader.Dispose()
            }
        } finally {
            $warehouseAppScriptStream.Dispose()
        }
        if (-not $warehouseAppScriptText.Contains('createSmartWarehouseScene') -or -not $warehouseAppScriptText.Contains('scene.js')) {
            throw 'Smart Warehouse Three.js app does not load its procedural scene module.'
        }

    } finally {
        $warehouseAppArchive.Dispose()
    }

    Copy-Item -LiteralPath $warehouseFmuSource -Destination (Join-Path $demoFmuDirectory 'SmartWarehouseCell.fmu') -Force
    foreach ($file in @(
        @{ Source = 'smart-warehouse-cell.glb'; Target = 'SmartWarehouseCell.glb' },
        @{ Source = 'SmartWarehouseCell.webapp.zip'; Target = 'SmartWarehouseCell.webapp.zip' },
        @{ Source = 'LICENSE.txt'; Target = 'SmartWarehouseCell.LICENSE.txt' }
    )) {
        $source = Join-Path $SmartWarehouseExamplePath $file.Source
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Smart Warehouse demo asset not found: $source"
        }
        Copy-Item -LiteralPath $source -Destination (Join-Path $demoFmuDirectory $file.Target) -Force
    }

    # The executor guide references this screenshot relative to its own directory.
    $fmuGuideImageSource = Join-Path $repositoryRoot 'docs\images\labstation-connectors-fmi.png'
    if (-not (Test-Path -LiteralPath $fmuGuideImageSource -PathType Leaf)) {
        throw "FMU Executor guide image not found: $fmuGuideImageSource"
    }
    $fmuGuideImageDirectory = Join-Path $packageDirectory 'docs\images'
    New-Item -ItemType Directory -Path $fmuGuideImageDirectory -Force | Out-Null
    Copy-Item -LiteralPath $fmuGuideImageSource -Destination (Join-Path $fmuGuideImageDirectory 'labstation-connectors-fmi.png') -Force

    if (Test-Path -LiteralPath $OutputPath) {
        Remove-Item -LiteralPath $OutputPath -Force
    }

    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $packageDirectory,
        $OutputPath,
        [System.IO.Compression.CompressionLevel]::Optimal,
        $true
    )

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($OutputPath)
    try {
        $entryNames = @($archive.Entries | ForEach-Object { $_.FullName -replace '\\', '/' })
        foreach ($name in $executableNames) {
            $expectedEntry = "Lab Station/$name"
            if ($entryNames -notcontains $expectedEntry) {
                throw "Release package is missing $expectedEntry"
            }
        }

        $expectedFmuEntries = @(
            'Lab Station/fmu-executor/README.md',
            'Lab Station/fmu-executor/VERSION',
            'Lab Station/fmu-executor/SOURCE.lock.json',
            'Lab Station/fmu-executor/runtime/FMUExecutor.exe',
            'Lab Station/fmu-executor/fmu-data/SmartWarehouseCell.fmu',
            'Lab Station/fmu-executor/fmu-data/SmartWarehouseCell.glb',
            'Lab Station/fmu-executor/fmu-data/SmartWarehouseCell.webapp.zip',
            'Lab Station/fmu-executor/fmu-data/SmartWarehouseCell.LICENSE.txt',
            'Lab Station/fmu-executor/fmu-data/Reference-FMUs.LICENSE.txt',
            'Lab Station/docs/images/labstation-connectors-fmi.png'
        )
        foreach ($modelName in $referenceFmuBinaries.Keys) {
            $expectedFmuEntries += "Lab Station/fmu-executor/fmu-data/$modelName.fmu"
        }
        foreach ($expectedEntry in $expectedFmuEntries) {
            if ($entryNames -notcontains $expectedEntry) {
                throw "Release package is missing $expectedEntry"
            }
        }

        if ($entryNames -match '^Lab Station/fmu-executor/tests(/|$)') {
            throw 'Release package must not contain FMU Executor tests.'
        }
        $packagedFmuModels = @($entryNames | Where-Object {
            $_ -match '^Lab Station/fmu-executor/fmu-data/.+\.fmu$'
        })
        if ($packagedFmuModels.Count -ne 7 -or $packagedFmuModels -notcontains 'Lab Station/fmu-executor/fmu-data/SmartWarehouseCell.fmu') {
            throw 'Release package must contain the Smart Warehouse demo and all six reference FMUs.'
        }
        $runtimePythonEntries = @($entryNames | Where-Object {
            $_ -match '^Lab Station/fmu-executor/runtime/_internal/python\d{2,3}\.dll$'
        })
        if ($runtimePythonEntries.Count -eq 0) {
            throw 'Release package is missing the bundled Python runtime payload.'
        }
        if ($entryNames -match '^Lab Station/fmu-executor/(app/|requirements\.txt$)') {
            throw 'Release package must contain the frozen FMU runtime, not source requiring a separate Python installation.'
        }
    } finally {
        $archive.Dispose()
    }

    Write-Host "Created release package: $OutputPath"
} finally {
    if (Test-Path -LiteralPath $stagingRoot) {
        Remove-Item -LiteralPath $stagingRoot -Recurse -Force
    }
}

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\camera\Manage-Camera.ps1')

$sandbox = Join-Path ([System.IO.Path]::GetTempPath()) ('labstation-camera-test-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $sandbox | Out-Null
try {
    $runtimePath = Join-Path $PSHOME 'powershell.exe'
    if ((Get-Binary $runtimePath 'test runtime') -ne $runtimePath) { throw 'A valid local executable was rejected.' }
    $device = "Lab's USB Camera"
    Write-CameraConfiguration $sandbox 'workbench' $device '192.168.10.32' '192.168.10.10' 8554 640 360 10 350
    $config = Get-Content -LiteralPath (Join-Path $sandbox 'mediamtx.yml') -Raw | ConvertFrom-Json
    $path = $config.paths.'cam-workbench-low'
    $capture = $config.authInternalUsers[0]
    $gateway = $config.authInternalUsers[1]
    if ($capture.ips[0] -ne '127.0.0.1' -or $capture.permissions[0].action -ne 'publish' -or
        $gateway.ips[0] -ne '192.168.10.10' -or $gateway.permissions[0].action -ne 'read' -or
        $capture.pass -eq $gateway.pass -or $gateway.pass.Length -ne 48) { throw 'Incorrect camera permissions.' }
    if ($path.overridePublisher -ne $false -or $path.runOnDemandCloseAfter -ne '2s' -or
        -not $path.runOnDemand.Contains(" -f dshow -i 'video=Lab'\''s USB Camera' ") -or
        -not $path.runOnDemand.Contains(' -an ') -or $path.runOnDemand.Contains($gateway.pass)) {
        throw 'Incorrect capture command.'
    }
    $export = Get-Content -LiteralPath (Join-Path $sandbox 'gateway-source.yml') -Raw
    if (-not $export.Contains("source: rtsp://gateway:$($gateway.pass)@192.168.10.32:8554/cam-workbench-low") -or
        $export.Contains($capture.pass)) { throw 'Incorrect Gateway source export.' }
    $catalogRoot = Join-Path $sandbox 'catalog'
    $catalogCamera = Join-Path $catalogRoot 'workbench'
    New-Item -ItemType Directory -Path $catalogCamera -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $sandbox 'gateway-source.yml') -Destination (Join-Path $catalogCamera 'gateway-source.yml')
    $catalog = Get-CameraCatalog $catalogRoot | ConvertFrom-Json
    $catalogJson = $catalog | ConvertTo-Json -Compress -Depth 4
    if ($catalog.cameras.Count -ne 1 -or $catalog.cameras[0].id -ne 'workbench' -or
        $catalog.cameras[0].profiles[0] -ne 'low' -or $catalogJson.Contains($gateway.pass)) {
        throw 'Camera catalog exposed a source secret or returned an incorrect profile list.'
    }
    if ((Get-CameraExport (Join-Path $catalogCamera 'gateway-source.yml')) -ne $export) {
        throw 'Camera source export differs from the Station-generated configuration.'
    }
    foreach ($ip in @('127.0.0.1', '203.0.113.9', '192.168.01.02')) {
        $accepted = $true
        try { Get-PrivateAddress $ip | Out-Null } catch { $accepted = $false }
        if ($accepted) { throw "Invalid address accepted: $ip" }
    }
    $lowFile = Join-Path $sandbox 'low.url'
    $highFile = Join-Path $sandbox 'high.url'
    try {
        Set-Content -LiteralPath $lowFile -Value 'rtsps://cam:fixture%40secret@192.168.99.25:322/live?stream=1' -Encoding UTF8
        Set-Content -LiteralPath $highFile -Value 'rtsps://cam:fixture%40secret@192.168.99.25:322/live?stream=0' -Encoding UTF8
        $low = Read-RTSPSource $lowFile
        $high = Read-RTSPSource $highFile
        $fingerprint = 'A' * 64
        Assert-IPCameraProfiles $low $high $fingerprint '192.168.10.32' '192.168.10.10'
        Write-IPCameraConfiguration $sandbox 'ipcam' '192.168.10.32' '192.168.10.10' 8555 $low $high $fingerprint
        $config = Get-Content -LiteralPath (Join-Path $sandbox 'mediamtx.yml') -Raw | ConvertFrom-Json
        $gateway = $config.authInternalUsers[0]
        if ($config.rtspAddress -ne '192.168.10.32:8555' -or
            $config.authInternalUsers.Count -ne 1 -or $gateway.ips[0] -ne '192.168.10.10' -or
            $gateway.permissions.Count -ne 2 -or @($gateway.permissions | Where-Object action -ne 'read').Count) {
            throw 'Unexpected IP relay bind or access permissions.'
        }
        foreach ($profile in @('low', 'high')) {
            $path = $config.paths."cam-ipcam-$profile"
            if ($path.source -ne (Get-Variable -Name $profile -ValueOnly).url -or
                $path.sourceOnDemand -ne $true -or $path.sourceFingerprint -cne ('a' * 64) -or
                $path.rtspTransport -ne 'tcp' -or $path.runOnDemand) {
                throw 'Expected an on-demand IP relay without a capture command.'
            }
        }
        $export = Get-Content -LiteralPath (Join-Path $sandbox 'gateway-source.yml') -Raw
        if ($export -match 'fixture|192\.168\.99\.25' -or
            -not $export.Contains("source: rtsp://gateway:$($gateway.pass)@192.168.10.32:8555/cam-ipcam-high")) {
            throw 'Unexpected IP relay export.'
        }
        Write-IPCameraConfiguration $sandbox 'ipcam' '192.168.10.32' '192.168.10.10' 8555 $low $null ''
        if ((Get-Content -LiteralPath (Join-Path $sandbox 'gateway-source.yml') -Raw).Contains('cam-ipcam-high')) {
            throw 'High source exported without being configured.'
        }
        Set-Content -LiteralPath $lowFile -Value 'rtsp://cam:fixture-secret@127.0.0.1/live'
        $failure = $null
        try { Read-RTSPSource $lowFile | Out-Null } catch { $failure = $_.Exception.Message }
        if (-not $failure -or $failure.Contains('fixture-secret')) { throw 'Untrusted source accepted or reflected in error.' }
    } finally {
        Remove-Item -LiteralPath $lowFile,$highFile -ErrorAction SilentlyContinue
    }
    if ($env:AHK_EXE) {
        $station = (Resolve-Path (Join-Path $PSScriptRoot '..\labstation\LabStation.ahk')).Path
        $stdout = Join-Path $sandbox 'camera-cli.stdout'
        $stderr = Join-Path $sandbox 'camera-cli.stderr'
        $missing = Join-Path $sandbox 'nonexistent.exe'
        $cli = Start-Process -FilePath $env:AHK_EXE -ArgumentList @(
            '/ErrorStdOut', ('"{0}"' -f $station), 'camera', 'devices', ('"--ffmpeg={0}"' -f $missing)
        ) -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden -PassThru
        try {
            $null = $cli.Handle
            if (-not $cli.WaitForExit(20000)) { throw 'The Station camera command did not exit.' }
            $message = Get-Content -LiteralPath $stdout -Raw
            if ($cli.ExitCode -ne 2 -or $message -notmatch 'nonexistent\.exe') {
                $errors = Get-Content -LiteralPath $stderr -Raw
                throw "Camera CLI returned $($cli.ExitCode) for a missing runtime. $message $errors"
            }
        } finally {
            if (-not $cli.HasExited) { Stop-Process -Id $cli.Id }
            Remove-Item -LiteralPath $stdout,$stderr -ErrorAction SilentlyContinue
        }
    }
    Write-Output 'Camera configuration checks passed.'
} finally {
    Remove-Item -LiteralPath (Join-Path $sandbox 'catalog') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-CameraFiles $sandbox
}

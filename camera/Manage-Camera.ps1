[CmdletBinding()]
param([string[]]$CameraArguments)

$ErrorActionPreference = 'Stop'
$root = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'DecentraLabs-LabStation-Cameras'
$taskPrefix = 'DecentraLabs Lab Station Camera '
$rulePrefix = 'DecentraLabs-LabStation-Camera-'

function Get-Option($options, [string]$name, $defaultValue) {
    if ($options.ContainsKey($name)) { return $options[$name] }
    return $defaultValue
}

function Get-Number($options, [string]$name, [int]$defaultValue, [int]$min, [int]$max) {
    $value = 0
    if (-not [int]::TryParse((Get-Option $options $name $defaultValue), [ref]$value) -or $value -lt $min -or $value -gt $max) {
        throw "Invalid --${name}. Expected an integer between $min and $max."
    }
    return $value
}

function Get-PrivateAddress([string]$address) {
    $parsed = $null
    if (-not [Net.IPAddress]::TryParse($address, [ref]$parsed) -or $parsed.AddressFamily -ne 'InterNetwork' -or
        $parsed.ToString() -ne $address) {
        throw 'Use an explicit private IPv4 address.'
    }
    $octets = $parsed.GetAddressBytes()
    if ($octets[0] -eq 10 -or ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
        ($octets[0] -eq 192 -and $octets[1] -eq 168)) { return $address }
    throw 'Station and Gateway must use private IPv4 addresses.'
}

function Show-InputDialog([string]$prompt, [string]$title, [string]$default = '') {
    if (-not [Environment]::UserInteractive) {
        throw 'Supply --gateway-address for discovery, or --gateway-ip and --station-ip for manual setup.'
    }
    Add-Type -AssemblyName Microsoft.VisualBasic
    return [Microsoft.VisualBasic.Interaction]::InputBox($prompt, $title, $default)
}

function Get-GatewayCameraAddresses($options) {
    $networkAccessKey = 'HKLM:\SOFTWARE\DecentraLabs\Lab Station\NetworkAccess'
    $gatewayAddress = Get-Option $options 'gateway-address' ''
    if (-not $gatewayAddress) {
        try { $gatewayAddress = (Get-ItemProperty -LiteralPath $networkAccessKey -Name GatewayConfigUrl -ErrorAction Stop).GatewayConfigUrl }
        catch { $gatewayAddress = '' }
    }
    if (-not $gatewayAddress) {
        $gatewayAddress = Show-InputDialog `
            'Enter the Lab Gateway HTTPS hostname or address. Leave blank to enter the source IP observed by this Station.' `
            'Lab Gateway address'
    }
    if (-not $gatewayAddress) { return @{} }

    try {
        if ($gatewayAddress -notmatch '^https://') { $gatewayAddress = 'https://' + $gatewayAddress }
        $gatewayUri = $null
        if (-not [Uri]::TryCreate($gatewayAddress, [UriKind]::Absolute, [ref]$gatewayUri) -or
            $gatewayUri.Scheme -ne 'https' -or $gatewayUri.Port -lt 1 -or $gatewayUri.Port -gt 65535 -or
            $gatewayUri.UserInfo -or $gatewayUri.Query -or $gatewayUri.Fragment -or $gatewayUri.AbsolutePath -ne '/') {
            throw 'Enter only a trusted Gateway HTTPS hostname or address, with an optional port and no path.'
        }
        $gatewayOrigin = $gatewayUri.GetLeftPart([UriPartial]::Authority).TrimEnd('/')
        if (-not (Test-Path -LiteralPath $networkAccessKey)) {
            New-Item -Path $networkAccessKey -Force | Out-Null
        }
        New-ItemProperty -LiteralPath $networkAccessKey -Name GatewayConfigUrl -Value $gatewayOrigin -PropertyType String -Force | Out-Null

        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Add-Type -AssemblyName System.Net.Http
        $handler = [Net.Http.HttpClientHandler]::new()
        $handler.AllowAutoRedirect = $false
        $client = [Net.Http.HttpClient]::new($handler)
        $client.Timeout = [TimeSpan]::FromSeconds(5)
        $client.MaxResponseContentBufferSize = 65536
        try {
            $response = $client.GetAsync($gatewayOrigin + '/.well-known/lab-station-network.json').GetAwaiter().GetResult()
            try {
                if (-not $response.IsSuccessStatusCode) { throw "Gateway returned HTTP $([int]$response.StatusCode)." }
                $body = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                $document = ConvertFrom-Json -InputObject $body -ErrorAction Stop
                if ($document.schemaVersion -ne 1 -or $document.networkMode -ne 'macvlan' -or
                    $document.available -isnot [bool] -or -not $document.available -or
                    $document.sourceAddressesAuthoritative -isnot [bool] -or -not $document.sourceAddressesAuthoritative) {
                    throw 'Gateway did not publish authoritative Station network settings.'
                }
                return @{
                    gateway = (Get-PrivateAddress ([string]$document.cameraGatewaySourceIp))
                    observedStation = [string]$document.observedStationIp
                }
            } finally {
                $response.Dispose()
            }
        } finally {
            $client.Dispose()
            $handler.Dispose()
        }
    } catch {
        return @{ error = $_.Exception.Message }
    }
}

function Get-Binary([string]$path, [string]$name) {
    if ($path -notmatch '^[a-zA-Z]:[\\/]' -or $path -match '["\r\n]') { throw "Pass the absolute local path for $name." }
    $item = Get-Item -LiteralPath $path
    if ($item.PSIsContainer -or $item.Extension -ine '.exe') { throw "Expected a standalone executable for $name." }
    return $item.FullName
}

function Read-RTSPSource([string]$file) {
    try {
        $entry = Get-Item -LiteralPath $file
        if ($entry.PSIsContainer -or $entry.Length -gt 8192) { throw 'Invalid source file' }
        $url = [IO.File]::ReadAllText($entry.FullName).Trim()
    } catch {
        throw 'Provide a readable RTSP URL file (up to 8 KiB).'
    }
    $uri = $null
    if ($url.Length -gt 4096 -or $url -match '[\x00-\x20\x7f$#\\]' -or
        $url -cnotmatch '^rtsps?://(?:[^/@?]+@)?(?<address>[0-9.]+)(?::(?<port>[0-9]+))?(?=[/?]|$)' -or
        -not [Uri]::TryCreate($url, [UriKind]::Absolute, [ref]$uri) -or $uri.Host -cne $Matches.address -or
        ($Matches.port -and $uri.Port -lt 1)) {
        throw 'Expected a single RTSP or RTSPS URL with a private IPv4 address and escaped credentials.'
    }
    return @{ url = $url; host = (Get-PrivateAddress $uri.Host); scheme = $uri.Scheme }
}

function Assert-IPCameraProfiles($low, $high, [string]$fingerprint, [string]$station, [string]$gateway) {
    if ($low.host -eq $station -or $low.host -eq $gateway) {
        throw 'The camera must use a private address distinct from Station and Gateway.'
    }
    if ($high -and ($high.host -ne $low.host -or $high.url -ceq $low.url)) {
        throw 'The high profile must use a different stream on the same camera address.'
    }
    if ($fingerprint -and ($fingerprint -notmatch '^[a-f0-9]{64}$' -or
        $low.scheme -ne 'rtsps' -or ($high -and $high.scheme -ne 'rtsps'))) {
        throw 'The SHA-256 fingerprint requires 64 hex digits and RTSPS for every profile.'
    }
}

function New-Password {
    $bytes = New-Object byte[] 24
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $random.GetBytes($bytes) } finally { $random.Dispose() }
    return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
}

function ConvertTo-MediaArgument([string]$value) {
    # MediaMTX parses hook commands using POSIX shell quoting on Windows too.
    return "'" + $value.Replace("'", "'\''") + "'"
}

function Initialize-PrivateDirectory {
    $admins = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
    $system = [Security.Principal.SecurityIdentifier]::new('S-1-5-18')
    $localService = [Security.Principal.SecurityIdentifier]::new('S-1-5-19')
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetOwner($admins)
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @($admins, $system, $localService)) {
        $access = if ($sid -eq $localService) { 'ReadAndExecute' } else { 'FullControl' }
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
            $sid, $access, 'ContainerInherit,ObjectInherit', 'None', 'Allow'))
    }
    if (-not (Test-Path -LiteralPath $root)) { [IO.Directory]::CreateDirectory($root, $acl) | Out-Null }
    $entry = Get-Item -LiteralPath $root -Force
    $current = Get-Acl -LiteralPath $root
    $dacl = [Security.AccessControl.AccessControlSections]::Access
    if (-not $entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $current.GetOwner([Security.Principal.SecurityIdentifier]) -ne $admins -or
        $current.GetSecurityDescriptorSddlForm($dacl) -ne $acl.GetSecurityDescriptorSddlForm($dacl)) {
        throw "Unexpected permissions or link at '$root'."
    }
}

function Write-CameraConfiguration($dir, $id, $device, $station, $gateway, $port, $width, $height, $fps, $kbps) {
    $route = "cam-$id-low"
    $publisher = New-Password
    $filter = "scale=${width}:${height}:force_original_aspect_ratio=decrease,pad=${width}:${height}:(ow-iw)/2:(oh-ih)/2,fps=$fps"
    $command = ('{0} -nostdin -hide_banner -loglevel warning -f dshow -i {1} ' +
        '-an -filter_threads 1 -vf "{2}" -c:v libx264 -threads 2 -profile:v baseline -pix_fmt yuv420p ' +
        '-preset ultrafast -tune zerolatency -g {3} -b:v {4}k -maxrate {4}k -bufsize {4}k ' +
        '-rtsp_transport tcp -f rtsp rtsp://capture:{5}@127.0.0.1:{6}/{7}') -f
        (ConvertTo-MediaArgument (Join-Path $dir 'ffmpeg.exe')), (ConvertTo-MediaArgument ("video=$device")),
        $filter, (2 * $fps), $kbps, $publisher, $port, $route
    $paths = [ordered]@{
        $route = @{
            runOnDemand = $command
            runOnDemandStartTimeout = '4s'
            runOnDemandCloseAfter = '2s'
            overridePublisher = $false
        }
    }
    $capture = @{ user = 'capture'; pass = $publisher; ips = @('127.0.0.1'); permissions = @(@{ action = 'publish'; path = $route }) }
    Write-StationRelayConfiguration $dir '0.0.0.0' $station $gateway $port $paths $capture
}

function Write-IPCameraConfiguration($dir, $id, $station, $gateway, $port, $low, $high, [string]$fingerprint) {
    $paths = [ordered]@{}
    $profiles = [ordered]@{ low = $low; high = $high }
    foreach ($profileName in $profiles.Keys) {
        if ($profiles[$profileName]) {
            $paths["cam-$id-$profileName"] = @{
                source = $profiles[$profileName].url
                sourceFingerprint = $fingerprint.ToLowerInvariant()
                sourceOnDemand = $true
                sourceOnDemandStartTimeout = '4s'
                sourceOnDemandCloseAfter = '2s'
                rtspTransport = 'tcp'
            }
        }
    }
    Write-StationRelayConfiguration $dir $station $station $gateway $port $paths
}

function Write-StationRelayConfiguration($dir, $bindIP, $station, $gateway, $port, $paths, $capture) {
    $reader = New-Password
    $permissions = @()
    $snippet = ''
    foreach ($route in $paths.Keys) {
        $permissions += @{ action = 'read'; path = $route }
        $snippet += "  ${route}:`r`n    source: rtsp://gateway:${reader}@${station}:${port}/${route}`r`n"
    }
    $authentication = @()
    if ($capture) { $authentication += $capture }
    $authentication += @{ user = 'gateway'; pass = $reader; ips = @($gateway); permissions = $permissions }
    $config = @{
        logLevel = 'info'
        rtsp = $true
        rtspAddress = "${bindIP}:$port"
        rtspTransports = @('tcp')
        rtmp = $false
        hls = $false
        srt = $false
        moq = $false
        webrtc = $false
        authInternalUsers = $authentication
        paths = $paths
    }
    $utf8 = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $dir 'mediamtx.yml'), ($config | ConvertTo-Json -Depth 10), $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'gateway-source.yml'), $snippet, $utf8)
}

function Remove-CameraFiles([string]$dir) {
    foreach ($file in @('ffmpeg.exe', 'mediamtx.exe', 'mediamtx.yml', 'gateway-source.yml')) {
        $path = Join-Path $dir $file
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
    [IO.Directory]::Delete($dir)
}

function Start-CameraTask([string]$taskName) {
    Enable-ScheduledTask -TaskName $taskName | Out-Null
    Start-ScheduledTask -TaskName $taskName
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    do {
        Start-Sleep -Milliseconds 250
        if ((Get-ScheduledTask -TaskName $taskName).State -eq 'Running') {
            Start-Sleep -Milliseconds 500
            if ((Get-ScheduledTask -TaskName $taskName).State -eq 'Running') { return }
        }
    } while ([DateTime]::UtcNow -lt $deadline)
    throw 'Camera task did not stay running. Check the port and runtime binaries.'
}

function Stop-CameraTask([string]$taskName) {
    Disable-ScheduledTask -TaskName $taskName | Out-Null
    Stop-ScheduledTask -TaskName $taskName
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    do {
        if ((Get-ScheduledTask -TaskName $taskName).State -ne 'Running') { return }
        Start-Sleep -Milliseconds 250
    } while ([DateTime]::UtcNow -lt $deadline)
    throw 'The camera task is still running.'
}

function Get-CameraCatalog([string]$cameraRoot = $root) {
    $cameras = @()
    if (-not (Test-Path -LiteralPath $cameraRoot -PathType Container)) {
        return (@{ cameras = @() } | ConvertTo-Json -Compress -Depth 4)
    }
    foreach ($entry in Get-ChildItem -LiteralPath $cameraRoot -Directory -Force) {
        if ($entry.Name -cnotmatch '^[a-z0-9][a-z0-9-]{0,47}$' -or
            ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        $sourceFile = Join-Path $entry.FullName 'gateway-source.yml'
        if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf)) { continue }
        $file = Get-Item -LiteralPath $sourceFile -Force
        if (($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -gt 16384) { continue }
        $lines = [IO.File]::ReadAllLines($sourceFile)
        $profiles = @()
        for ($i = 0; $i + 1 -lt $lines.Count; $i += 2) {
            if ($lines[$i] -cmatch '^  cam-([a-z0-9][a-z0-9-]{0,47})-(low|high):$') {
                $sourceId = $Matches[1]
                $profileName = $Matches[2]
                if ($sourceId -ceq $entry.Name -and $lines[$i + 1] -cmatch '^    source: rtsp://[^\s]+$') {
                    $profiles += $profileName
                } else {
                    $profiles = @()
                    break
                }
            } else {
                $profiles = @()
                break
            }
        }
        if ($profiles -contains 'low' -and ($profiles | Select-Object -Unique).Count -eq $profiles.Count) {
            if ($cameras.Count -ge 64) { throw 'Camera inventory exceeds the supported limit.' }
            $ordered = @()
            foreach ($profileName in @('low', 'high')) {
                if ($profiles -contains $profileName) { $ordered += $profileName }
            }
            $cameras += @{ id = $entry.Name; profiles = $ordered }
        }
    }
    return (@{ cameras = @($cameras) } | ConvertTo-Json -Compress -Depth 4)
}

function Get-CameraExport([string]$sourceFile) {
    if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf)) { throw 'Camera is not configured.' }
    $entry = Get-Item -LiteralPath $sourceFile -Force
    if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $entry.Length -gt 16384) {
        throw 'Camera source configuration is invalid.'
    }
    return [IO.File]::ReadAllText($entry.FullName, [Text.Encoding]::UTF8)
}

if ($MyInvocation.InvocationName -eq '.') { return }

try {
    if ($CameraArguments.Count -eq 0) { throw 'Usage: camera devices --ffmpeg=PATH | <configure|configure-ip|status|start|stop|remove> ID [--option=value]' }
    $action = $CameraArguments[0]
    $ipMode = $action -eq 'configure-ip'
    $catalogMode = $action -eq 'catalog'
    $exportMode = $action -eq 'export'
    $options = @{}
    $allowed = @()
    $offset = if ($catalogMode) { 1 } else { 2 }
    if ($action -eq 'devices') {
        $offset = 1
        $allowed = @('ffmpeg')
    } elseif ($ipMode) {
        $allowed = @('source-file', 'high-source-file', 'source-fingerprint', 'station-ip', 'gateway-ip', 'gateway-address', 'mediamtx', 'port')
    } elseif ($action -eq 'configure') {
        $allowed = @('device', 'station-ip', 'gateway-ip', 'gateway-address', 'mediamtx', 'ffmpeg', 'port', 'width', 'height', 'fps', 'kbps')
    }
    for ($i = $offset; $i -lt $CameraArguments.Count; $i++) {
        if ($CameraArguments[$i] -notmatch '^--([a-z-]+)=(.+)$' -or $Matches[1] -notin $allowed -or $options.ContainsKey($Matches[1])) {
            throw 'Invalid camera option. Use --option=value once per option.'
        }
        $options[$Matches[1]] = $Matches[2]
    }
    if ($action -eq 'devices') {
        $ffmpeg = Get-Binary (Get-Option $options 'ffmpeg' '') 'FFmpeg'
        $ErrorActionPreference = 'Continue'
        & $ffmpeg -hide_banner -list_devices true -f dshow -i dummy 2>&1 | ForEach-Object { $_.ToString() }
        exit 0
    }
    if (-not $catalogMode -and ($CameraArguments.Count -lt 2 -or $CameraArguments[1] -cnotmatch '^[a-z0-9][a-z0-9-]{0,47}$')) {
        throw 'Supply a camera ID of 1 to 48 lowercase letters, digits or hyphens starting with a letter or digit.'
    }
    $operator = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $operator.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Run camera management in an elevated PowerShell session.' }
    Initialize-PrivateDirectory
    $id = if ($catalogMode) { 'catalog' } else { $CameraArguments[1] }
    $dir = Join-Path $root $id
    $taskName = $taskPrefix + $id
    $ruleName = $rulePrefix + $id
    $gatewayFile = Join-Path $dir 'gateway-source.yml'
    if ($catalogMode) {
        Write-Output (Get-CameraCatalog $root)
        exit 0
    }
    if ($exportMode) {
        Write-Output (Get-CameraExport (Join-Path $dir 'gateway-source.yml')) -NoEnumerate
        exit 0
    }
    if ($action -ne 'configure' -and -not $ipMode) {
        if (-not (Test-Path -LiteralPath $gatewayFile -PathType Leaf)) { throw 'Camera is not configured.' }
        switch ($action) {
            'status' {
                $task = Get-ScheduledTask -TaskName $taskName
                $result = Get-ScheduledTaskInfo -TaskName $taskName
                Write-Output "Capture service: $($task.State), last task result $($result.LastTaskResult)"
                Write-Output "Gateway source configuration: $gatewayFile"
            }
            'start' { Start-CameraTask $taskName }
            'stop' { Stop-CameraTask $taskName }
            'remove' {
                if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
                    Stop-CameraTask $taskName
                    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
                }
                if (Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue) {
                    Remove-NetFirewallRule -Name $ruleName
                }
                Remove-CameraFiles $dir
            }
            default { throw 'Unknown camera action.' }
        }
        exit 0
    }
    $station = Get-Option $options 'station-ip' ''
    $gateway = Get-Option $options 'gateway-ip' ''
    if (-not $gateway) {
        $discovered = Get-GatewayCameraAddresses $options
        $gateway = $discovered.gateway
        if (-not $gateway) {
            $prompt = 'Enter the private IPv4 source address that this Station sees for the Gateway camera relay.'
            if ($discovered.error) { $prompt = "Gateway camera source discovery failed ($($discovered.error)). $prompt" }
            $gateway = Show-InputDialog $prompt 'Gateway camera source IP'
        }
        if (-not $station -and $discovered.observedStation) {
            try {
                $candidate = Get-PrivateAddress $discovered.observedStation
                if ($candidate -ne $gateway -and
                    (Get-NetIPAddress -IPAddress $candidate -AddressFamily IPv4 -AddressState Preferred -ErrorAction SilentlyContinue)) {
                    $station = $candidate
                }
            } catch {
                # Keep the manual prompt if the observed address is invalid.
            }
        }
    }
    $gateway = Get-PrivateAddress $gateway
    if (-not $station) {
        $station = Show-InputDialog 'Enter the private IPv4 address of this Station that the Gateway camera relay can reach.' 'Station camera address'
    }
    $station = Get-PrivateAddress $station
    if ($station -eq $gateway) { throw 'Station and Gateway addresses must differ.' }
    if (-not (Get-NetIPAddress -IPAddress $station -AddressFamily IPv4 -ErrorAction SilentlyContinue)) {
        throw 'Station address is not assigned to a local interface.'
    }
    $mediaMTX = Get-Binary (Get-Option $options 'mediamtx' '') 'MediaMTX'
    $port = Get-Number $options 'port' 8554 1024 65535
    if ($ipMode) {
        $low = Read-RTSPSource (Get-Option $options 'source-file' '')
        $high = $null
        if ($options.ContainsKey('high-source-file')) { $high = Read-RTSPSource $options['high-source-file'] }
        $fingerprint = Get-Option $options 'source-fingerprint' ''
        Assert-IPCameraProfiles $low $high $fingerprint $station $gateway
    } else {
        $device = Get-Option $options 'device' ''
        if (-not $device -or $device.Length -gt 300 -or $device -match '["%$\x00-\x1f]' -or $device.EndsWith('\')) {
            throw 'Use the DirectShow device name from camera devices.'
        }
        $ffmpeg = Get-Binary (Get-Option $options 'ffmpeg' '') 'FFmpeg'
        $width = Get-Number $options 'width' 640 160 1920
        $height = Get-Number $options 'height' 360 120 1080
        $fps = Get-Number $options 'fps' 10 1 30
        $kbps = Get-Number $options 'kbps' 350 80 3000
        if ($width % 2 -ne 0 -or $height % 2 -ne 0) { throw 'Camera dimensions must be even.' }
    }
    if (Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) {
        throw 'The RTSP port is already in use. Choose a free port.'
    }
    if ((Test-Path -LiteralPath $dir) -or (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) -or
        (Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue)) {
        throw 'Camera already configured. Remove it before changing the capture configuration.'
    }
    New-Item -ItemType Directory -Path $dir | Out-Null
    $taskCreated = $false
    $ruleCreated = $false
    try {
        $server = Join-Path $dir 'mediamtx.exe'
        Copy-Item -LiteralPath $mediaMTX -Destination $server
        if ($ipMode) {
            Write-IPCameraConfiguration $dir $id $station $gateway $port $low $high $fingerprint
        } else {
            Copy-Item -LiteralPath $ffmpeg -Destination (Join-Path $dir 'ffmpeg.exe')
            Write-CameraConfiguration $dir $id $device $station $gateway $port $width $height $fps $kbps
        }
        New-NetFirewallRule -Name $ruleName -DisplayName "$taskPrefix$id" -Program $server -Direction Inbound -Action Allow `
            -Protocol TCP -LocalPort $port -LocalAddress $station -RemoteAddress $gateway -Profile Any | Out-Null
        $ruleCreated = $true
        $taskAction = New-ScheduledTaskAction -Execute $server -Argument ('"{0}"' -f (Join-Path $dir 'mediamtx.yml')) -WorkingDirectory $dir
        $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-19' -LogonType ServiceAccount
        $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 `
            -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
        Register-ScheduledTask -TaskName $taskName -Action $taskAction -Trigger (New-ScheduledTaskTrigger -AtStartup) `
            -Principal $principal -Settings $settings | Out-Null
        $taskCreated = $true
        Start-CameraTask $taskName
        Write-Output "Camera configured. Merge $gatewayFile under paths in the Gateway relay configuration."
    } catch {
        if ($taskCreated) {
            Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        }
        if ($ruleCreated) { Remove-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue }
        Remove-CameraFiles $dir
        throw
    }
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}

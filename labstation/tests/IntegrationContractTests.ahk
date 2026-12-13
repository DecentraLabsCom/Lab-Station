#Requires AutoHotkey v2.0
#Include TestSupport.ahk
#Include ..\core\Json.ahk
#Include ..\core\Config.ahk
#Include ..\system\WinRM.ahk

errors := []

AssertContains(path, source, expected, &errors) {
    if !InStr(source, expected)
        errors.Push(path . ": missing contract fragment: " . expected)
}

AssertNotContains(path, source, unexpected, &errors) {
    if InStr(source, unexpected)
        errors.Push(path . ": unexpected contract fragment: " . unexpected)
}

try {
    json := LS_ToJson(Map(
        "path", "C:\Lab Station\status.json",
        "quote", "a" . Chr(34) . "b",
        "newline", "line`nnext"
    ))
    parsed := LS_ParseJson(json)
    if (parsed["path"] != "C:\Lab Station\status.json")
        errors.Push("json: Windows paths must round-trip through the station serializer")
    if (parsed["quote"] != "a" . Chr(34) . "b")
        errors.Push("json: quotes must round-trip through the station serializer")
    if (parsed["newline"] != "line`nnext")
        errors.Push("json: control characters must round-trip through the station serializer")
    listJson := LS_ToJson(Map("items", [Map("id", "1")], "textOne", "1"))
    if !InStr(listJson, '"items":[{')
        errors.Push("json: AHK arrays must serialize as JSON arrays")
    listParsed := LS_ParseJson(listJson)
    if (Type(listParsed["items"]) != "Array" || Type(listParsed["items"][1]["id"]) != "String")
        errors.Push("json: string values and arrays must retain their JSON types")
    emptyCollectionsJson := LS_ToJson(Map("object", Map(), "array", []))
    emptyCollections := LS_ParseJson(emptyCollectionsJson)
    if (Type(emptyCollections["object"]) != "Map" || Type(emptyCollections["array"]) != "Array")
        errors.Push("json: empty maps and arrays must retain distinct JSON types")
    wrappedNumberJson := LS_ToJson(Map("zero", LS_JsonNumberValue(0), "falseValue", false))
    AssertContains("json", wrappedNumberJson, '"zero":0', &errors)
    AssertContains("json", wrappedNumberJson, '"falseValue":false', &errors)
} catch as e {
    errors.Push("json: serialization contract threw - " . e.Message)
}

try {
    winrmSource := FileRead(A_ScriptDir . "\..\system\WinRM.ahk", "UTF-8")
    firewallSource := FileRead(A_ScriptDir . "\..\system\FirewallManager.ahk", "UTF-8")
    enrollmentSource := FileRead(A_ScriptDir . "\..\setup\WinRMEnrollment.ahk", "UTF-8")
    appSource := FileRead(A_ScriptDir . "\..\LabStation.ahk", "UTF-8")
    configureScript := LS_WinRM.BuildConfigureScript("LabGatewaySvc")
    networkProfileQuery := LS_WinRM.BuildActivePublicNetworkProfileQuery()
    AssertContains("winrm", networkProfileQuery, "NetworkCategory -eq 'Public'", &errors)
    AssertContains("winrm", networkProfileQuery, "IPv4Connectivity", &errors)
    AssertContains("winrm", networkProfileQuery, "IPv6Connectivity", &errors)
    AssertContains("winrm", networkProfileQuery, "NoTraffic", &errors)
    AssertContains("winrm", winrmSource, "GetActivePublicNetworkProfiles()", &errors)
    AssertContains("winrm", winrmSource, "Lab Station will not change this Windows-wide setting automatically", &errors)
    AssertContains("winrm", configureScript, "Transport=HTTPS", &errors)
    AssertContains("winrm", configureScript, "5986", &errors)
    AssertContains("winrm", configureScript, "AllowUnencrypted", &errors)
    AssertContains("winrm", configureScript, "$winrmSetting = '@{' + $Key", &errors)
    AssertContains("winrm", configureScript, "& winrm set $WinRMPath $winrmSetting", &errors)
    AssertContains("winrm", configureScript, "Certificate", &errors)
    AssertContains("winrm", configureScript, "WinRM certificate SHA-256 fingerprint", &errors)
    AssertContains("winrm", appSource, "Compare the SHA-256 certificate fingerprint in this log", &errors)
    AssertContains("winrm", winrmSource, "Get-WSManInstance -ResourceURI 'winrm/config/listener'", &errors)
    AssertContains("winrm", winrmSource, "CertificateThumbprint", &errors)
    ; The source contains literal AHK escape markers before PowerShell '$'.
    AssertContains("winrm", winrmSource, "listenerBlocks", &errors)
    AssertContains("winrm", winrmSource, "isEnabledBlock", &errors)
    AssertContains("winrm", winrmSource, "function ConvertTo-BooleanValue", &errors)
    AssertContains("winrm", winrmSource, "if (" . Chr(36) . "text -match '^(?i:true", &errors)
    AssertNotContains("winrm", winrmSource, "[bool](Get-Item WSMan:\\localhost\\Service\\AllowUnencrypted", &errors)
    AssertContains("winrm", configureScript, "LabStation-WinRM-HTTPS", &errors)
    AssertNotContains("winrm", configureScript, "localport=5985", &errors)
    AssertContains("winrm", configureScript, "DECENTRALABS_SETUP_WINRM_PASSWORD", &errors)
    AssertContains("winrm", configureScript, "Remove-Item Env:\DECENTRALABS_SETUP_WINRM_PASSWORD", &errors)
    AssertNotContains("winrm", configureScript, "test-password", &errors)
    AssertContains("station-network", firewallSource, "/.well-known/lab-station-network.json", &errors)
    AssertContains("station-network", firewallSource, "MaximumRedirection 0", &errors)
    AssertContains("station-network", firewallSource, "sourceAddressesAuthoritative", &errors)
    AssertContains("station-network", firewallSource, "ParseGatewayScopesResponse", &errors)
    AssertContains("winrm-enrollment", enrollmentSource, "Disable redirection", &errors)
    AssertContains("winrm-enrollment", enrollmentSource, "BCryptGenRandom", &errors)
    AssertContains("winrm-enrollment", enrollmentSource, "X-Station-Enrollment-Code", &errors)
} catch as e {
    errors.Push("winrm: contract threw - " . e.Message)
}

try {
    cameraSource := FileRead(A_ScriptDir . "\..\..\camera\Manage-Camera.ps1", "UTF-8")
    AssertContains("camera-network", cameraSource, "Get-GatewayCameraAddresses", &errors)
    AssertContains("camera-network", cameraSource, "/.well-known/lab-station-network.json", &errors)
    AssertContains("camera-network", cameraSource, "AllowAutoRedirect = " . Chr(36) . "false", &errors)
    AssertContains("camera-network", cameraSource, "MaxResponseContentBufferSize = 65536", &errors)
    AssertContains("camera-network", cameraSource, "sourceAddressesAuthoritative", &errors)
    AssertContains("camera-network", cameraSource, "cameraGatewaySourceIp", &errors)
    AssertContains("camera-network", cameraSource, "GatewayConfigUrl", &errors)
    AssertContains("camera-network", cameraSource, "Gateway camera source discovery failed", &errors)
} catch as e {
    errors.Push("camera-network: contract threw - " . e.Message)
}

try {
    statusSource := FileRead(A_ScriptDir . "\..\diagnostics\Status.ahk", "UTF-8")
    energySource := FileRead(A_ScriptDir . "\..\system\EnergyAudit.ahk", "UTF-8")
    wakeSource := FileRead(A_ScriptDir . "\..\system\WakeOnLan.ahk", "UTF-8")
    AssertContains("status", statusSource, 'summary["ready"]', &errors)
    AssertContains("status", statusSource, 'data["managementCapabilities"]', &errors)
    AssertNotContains("status", statusSource, ">nul 2>&1", &errors)
    AssertContains("energy", energySource, "TrimStart([char]'*')", &errors)
    AssertContains("energy", energySource, "advancedWakeOnMagicPacketRegistryValue", &errors)
    AssertContains("wake", wakeSource, "-RegistryKeyword", &errors)
    AssertContains("wake", wakeSource, "wake_armed", &errors)
    AssertContains("wake", wakeSource, "Get-WakeAdvancedState", &errors)
    wakeDeviceEnableTrue := Chr(96) . Chr(36) . "device.Enable = " . Chr(96) . Chr(36) . "true"
    wakeDeviceEnableFalse := Chr(96) . Chr(36) . "device.Enable = " . Chr(96) . Chr(36) . "false"
    AssertContains("wake", wakeSource, wakeDeviceEnableTrue, &errors)
    AssertNotContains("wake", wakeSource, wakeDeviceEnableFalse, &errors)
    AssertContains("wake", wakeSource, "LS_RunPowerShellCapture", &errors)
} catch as e {
    errors.Push("status: contract threw - " . e.Message)
}

try {
    entrypoint := FileRead(A_ScriptDir . "\..\LabStation.ahk", "UTF-8")
    commandQueue := FileRead(A_ScriptDir . "\..\service\CommandQueue.ahk", "UTF-8")
    sessionManager := FileRead(A_ScriptDir . "\..\service\SessionManager.ahk", "UTF-8")
    AssertContains("cli", entrypoint, "LS_ShowMessage", &errors)
    AssertContains("cli", entrypoint, "LS_WriteStdout", &errors)
    AssertContains("cli", entrypoint, "status-json could not write to stdout", &errors)
    AssertContains("cli", entrypoint, "ExitApp(commandExitCode)", &errors)
    telemetryContract := "LS_PublishTelemetryBestEffort(" . Chr(34) . "power action" . Chr(34) . ")"
    AssertContains("cli", entrypoint, telemetryContract, &errors)
    AssertContains("command-queue", commandQueue, telemetryContract, &errors)
    AssertContains("session-release", sessionManager, "NO_ACTIVE_SESSION", &errors)
    AssertContains("session-release", sessionManager, "release already satisfied", &errors)
    AssertContains("session-release", sessionManager, "Unable to log off active session", &errors)
    AssertContains("lease-dispatch", entrypoint, 'case "lease-dispatch"', &errors)
    AssertContains("lease-dispatch", entrypoint, "LS_JsonNumberValue(0)", &errors)
    leaseDispatcher := FileRead(A_ScriptDir . "\..\service\LeaseDispatcher.ahk", "UTF-8")
    AssertContains("lease-dispatch", leaseDispatcher, "STATION_OPERATION_RECOVERY_REQUIRED", &errors)
    AssertContains("lease-dispatch", leaseDispatcher, "STATION_OPERATION_ID_CONFLICT", &errors)
    AssertContains("lease-dispatch", leaseDispatcher, "CreateMutexW", &errors)
} catch as e {
    errors.Push("cli: contract threw - " . e.Message)
}

try {
    headless := LS_IsHeadlessSession()
    if (headless != true && headless != false)
        errors.Push("cli: headless-session detector must return a boolean")
} catch as e {
    errors.Push("cli: headless-session detector threw - " . e.Message)
}

if (errors.Length > 0) {
    for _, message in errors
        LS_TestOutput(message . "`n")
    ExitApp(1)
}

LS_TestOutput("IntegrationContractTests passed`n")
ExitApp(0)

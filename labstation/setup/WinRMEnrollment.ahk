#Requires AutoHotkey v2.0
#Include ..\system\WinRM.ahk

class LS_WinRMEnrollment {
    static Prompt() {
        input := InputBox(
            "Paste the Windows enrollment code for this Station from Lab Manager. Leave blank for manual setup.",
            "Lab Station enrollment",
            "w670 h165 Password"
        )
        if (input.Result != "OK")
            return false
        code := Trim(input.Value)
        if (code = "")
            return ""
        try {
            enrollment := this.ParseInput(code)
            target := this.ParseTarget(this.Request(enrollment))
            if (!this.AddressBelongsToStation(target["address"]))
                throw Error("The registered Windows address does not match an address on this Station. Use manual setup if the address is translated.")
            enrollment["profile"] := target["profile"]
            profileDetails := target["profile"] != "" ? " with the " . target["profile"] . " profile" : ""
            if (MsgBox("Enroll this Windows Station as " . target["host"] . " (" . target["address"] . ")" . profileDetails . "?",
                    "Confirm Lab Station", "YesNo Icon?") != "Yes")
                return false
            return enrollment
        } catch as error {
            MsgBox(error.Message, "Lab Station enrollment", "OK Iconx")
            return false
        }
    }

    static ParseInput(value) {
        parts := StrSplit(Trim(value), "|")
        if (parts.Length != 2 || !RegExMatch(parts[2], "^[A-Za-z0-9_-]{43}$"))
            throw Error("The enrollment code is invalid.")
        return Map("origin", LS_FirewallManager.NormalizeGatewayConfigUrl(parts[1]), "code", parts[2])
    }

    static ParseTarget(target) {
        if (!(target is Map)
            || !RegExMatch(target.Get("host", ""), "i)^[a-z0-9][a-z0-9_.-]{0,127}$")
            || !RegExMatch(target.Get("address", ""), "i)^[a-z0-9.:-]{1,253}$")
            || target.Get("port", 0) != 5986) {
            throw Error("Lab Gateway returned an invalid Windows enrollment target.")
        }
        profile := target.Get("profile", "")
        if (profile != "" && profile != "dedicated" && profile != "hybrid")
            throw Error("Lab Gateway returned an invalid Windows Station profile.")
        return target
    }

    static AddressBelongsToStation(address) {
        if (!RegExMatch(address, "i)^[a-z0-9.:-]{1,253}$"))
            return false
        script := "`$ErrorActionPreference = 'Stop'`n"
            . "`$target = [Net.Dns]::GetHostAddresses('" . address . "') | ForEach-Object { `$_.ToString() }`n"
            . "`$local = @(Get-NetIPAddress -AddressState Preferred | Select-Object -ExpandProperty IPAddress)`n"
            . "if (@(`$target | Where-Object { `$_ -in `$local -and `$_ -ne '127.0.0.1' -and `$_ -ne '::1' }).Count -gt 0) { Write-Output 'LABSTATION_ENROLLMENT_LOCAL' }"
        result := LS_RunPowerShellCapture(script, "Confirm Windows enrollment target address", 10000)
        return result["exitCode"] = 0 && Trim(result["stdout"], " `t`r`n") = "LABSTATION_ENROLLMENT_LOCAL"
    }

    static Request(enrollment, password := "", fingerprint := "") {
        upload := password != ""
        request := ComObject("WinHttp.WinHttpRequest.5.1")
        request.Open(upload ? "POST" : "GET",
            enrollment["origin"] . "/.well-known/lab-station-winrm-enrollment", false)
        request.Option[6] := false ; Disable redirection, including to a different HTTPS origin.
        request.SetTimeouts(5000, 5000, 5000, 10000)
        request.SetRequestHeader("X-Station-Enrollment-Code", enrollment["code"])
        if (upload)
            request.SetRequestHeader("Content-Type", "application/json")
        try {
            if (upload)
                request.Send(LS_ToJson(Map("password", password, "fingerprint", fingerprint)))
            else
                request.Send()
        } catch {
            throw Error("Lab Gateway could not be reached over trusted HTTPS.")
        }
        try response := LS_ParseJson(request.ResponseText)
        catch
            throw Error("Lab Gateway returned an invalid enrollment response.")
        if (request.Status < 200 || request.Status >= 300) {
            message := response is Map ? response.Get("error", "") : ""
            throw Error(message != "" ? SubStr(message, 1, 200) : "Lab Gateway declined the enrollment request.")
        }
        return response
    }

    static GeneratePassword() {
        bytes := Buffer(32)
        if (DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", bytes.Ptr, "UInt", bytes.Size, "UInt", 2, "Int") != 0)
            throw Error("Windows could not generate a secure WinRM password.")
        password := "W!"
        Loop bytes.Size
            password .= Format("{:02x}", NumGet(bytes, A_Index - 1, "UChar"))
        return password
    }
}

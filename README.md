---
description: Windows implementation of DecentraLabs Lab Station, paired with the Linux station agent.
---

# Lab Station (Windows)

[![Tests](https://github.com/DecentraLabsCom/Lab-Station/actions/workflows/tests.yml/badge.svg)](https://github.com/DecentraLabsCom/Lab-Station/actions/workflows/tests.yml)
[![Security](https://github.com/DecentraLabsCom/Lab-Station/actions/workflows/codeql.yml/badge.svg)](https://github.com/DecentraLabsCom/Lab-Station/actions/workflows/codeql.yml)
[![Release](https://github.com/DecentraLabsCom/Lab-Station/actions/workflows/release.yml/badge.svg)](https://github.com/DecentraLabsCom/Lab-Station/actions/workflows/release.yml)

This is the Windows implementation of DecentraLabs **Lab Station**. It is the
Windows counterpart to [Lab Station (Linux)](https://github.com/DecentraLabsCom/Lab-Station-Linux).
Both implementations integrate with Lab Gateway and emit Station Contract v3;
the management transport and host-specific controls differ by platform.

The Windows application is built around the AutoHotkey-based station agent and
the separate [AppControl RemoteApp launcher](remote-app/README.md).

## Product and platform support

Lab Station prepares and operates a Windows workstation for remote laboratory
sessions. It provides setup and profile management, station status, power and
Wake-on-LAN controls, session preparation and recovery. Lab Gateway remains the
authority for remote reservations and the per-host trust decision.

## Deployment profiles

| Profile | Intended use |
|---|---|
| `dedicated` | Remote laboratory workstation. LABUSER is used for remote sessions; AutoAdminLogon remains disabled and local mode is unavailable. Prepare warns all local sessions, then hands the station to the reservation after the grace period without asking for confirmation. If a warning cannot be sent, Prepare leaves sessions open and fails safely. |
| `hybrid` | Workstation shared with local users. AutoAdminLogon remains disabled, and local sessions can be protected during remote reservations. |

The optional FMU Executor can accompany either profile. See
[FMU execution](#optional-fmu-execution).

## Install and operate

The recommended installation is `Lab-Station.zip` from the
[Windows releases](https://github.com/DecentraLabsCom/Lab-Station/releases).
Extract it as one unit and run the setup wizard from an elevated PowerShell
session:

```powershell
Expand-Archive .\Lab-Station.zip -DestinationPath C:\LabStation -Force
Set-Location 'C:\LabStation\Lab Station'
.\LabStation.exe setup
```

The wizard guides profile selection and station configuration. It first asks
for an optional Windows enrollment code from **Lab Manager → Lab Station Ops**.
The code supplies the HTTPS address and registered profile and returns the
generated WinRM credential to Lab Gateway without copying a password. Confirm
the WinRM certificate fingerprint in Lab Manager after setup. For manual
installation, leave the code blank. The wizard asks for the Lab Gateway HTTPS
address and reads its trusted network document when
available; if discovery is unavailable or the published sources are not
authoritative, it asks for the source addresses Windows sees for
Guacamole/`guacd` RDP and Gateway WinRM traffic. See
[Windows security hardening](docs/windows-security-hardening.md) for source
address fallback guidance and dedicated-profile restrictions. For a source
checkout or compiled development build, use
[Development, build and verification](docs/development.md).

Useful status checks from the installed directory:

```powershell
.\LabStation.exe status-json
.\LabStation.exe winrm status
.\LabStation.exe service status
```

## Lab Gateway integration

Gateway manages Windows stations over authenticated WinRM HTTPS. Lab Station
configures the listener and exports its public certificate; Gateway stores and
checks trust separately for each host. Remote lab applications are launched
through AppControl. The station exposes the shared Contract v3 status and
operation model.

See [WinRM command contract](docs/winrm-command-contract.md),
[Status and heartbeat](docs/status-and-heartbeat.md), and the
[AppControl guide](remote-app/README.md) for the detailed contracts and setup.

## Optional FMU execution

The Windows release package includes the optional shared FMU Executor. Lab
Station manages its lifecycle when Gateway is configured for the Station FMU
backend. See [FMU Executor on Windows Lab Station](docs/fmu-executor.md) for
the package contents and station-specific integration; the shared Executor
repository owns runtime configuration and execution behavior.

## Development and releases

The station application is developed with AutoHotkey v2. Release builds package
the desktop application, AppControl, and optional FMU Executor runtime. Build,
test, and release instructions are in
[Development, build and verification](docs/development.md).

## Documentation

| Topic | Guide |
|---|---|
| Shared station navigation | [Documentation contents](SUMMARY.md) |
| WinRM, Gateway trust, and commands | [WinRM command contract](docs/winrm-command-contract.md) |
| Windows firewall, AutoAdminLogon cleanup, and LABUSER restrictions | [Windows security hardening](docs/windows-security-hardening.md) |
| Status, heartbeat, and schemas | [Status and heartbeat contract](docs/status-and-heartbeat.md), [status JSON schema](docs/status-json-schema.md), [heartbeat schema](docs/heartbeat-schema.md) |
| Operational logs | [Shared log format, detail, rotation, and retention](docs/logging-policy.md) |
| Shared local-use workstations | [Hybrid operations](docs/hybrid-operations.md) |
| RemoteApp launch behavior | [AppControl](remote-app/README.md) and [Windows configuration](remote-app/windows-configuration.md) |
| FMU Executor on Windows | [Station integration and package contents](docs/fmu-executor.md) |
| USB and private IP video | [Camera setup and operation](docs/usb-cameras.md) |
| Build and verification | [Development guide](docs/development.md) |

For topics not covered by these guides, the
[Lab Station Linux README](https://github.com/DecentraLabsCom/Lab-Station-Linux/blob/main/README.md)
is the companion platform overview.

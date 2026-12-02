# Changelog

## [Unreleased]

## [3.11.0] - 2026-12-02

### Added
- Configure USB and private IP camera relays from the Station, then expose a
  Gateway-ready source export without copying files manually.
- Retrieve the public WinRM certificate from a configured Station in Lab
  Manager, verify its SHA-256 fingerprint, and save host-specific TLS trust.

## [3.10.1] - 2026-11-21

### Fixed
- On Dedicated, release local non-LABUSER console sessions during both
  reservation-bound and administrative Release while preserving local LABUSER.
- Preserve zero RDP disconnected-session limits as numeric JSON and let Setup
  fall back to the local policy value when the WMI setter does not persist it.
- Report the effective RDP limit and source when Setup cannot verify the
  required safety window, and include the observed limit in readiness issues.

## [3.10.0] - 2026-11-20

### Changed
- Give reservation disconnect cleanup one local retry 25 seconds after its
  first attempt, matching Linux and preserving time for Gateway's 180-second
  `release-session` fallback.

## [3.9.0] - 2026-11-19

### Added
- Keep disconnected RDP workspaces available for a 120-second reconnect window
  during reservations, then close the applications and disconnected desktop
  locally when the close result is published successfully.
- Keep a 240-second Windows disconnected-session limit as the final fallback,
  leaving time for Gateway's 180-second `release-session` retry when local
  cleanup or its report fails.

## [3.8.0] - 2026-11-17

### Changed
- Apply profile-specific Prepare handoffs: Hybrid requires confirmation when
  session eviction is enabled; Dedicated warns, waits through the grace period,
  and hands off without an accept/decline prompt.
- Authorize residual remote LABUSER handoffs from Gateway reservation evidence
  and exact OS session IDs; protect active reservation leases from unrelated
  Prepare, Release, and local-mode actions.
- Keep local mode Hybrid-only and disable its Panel control on Dedicated.

### Fixed
- Reconcile `recovery-required` leases with fresh lease-bound Release attempts,
  preserving protected sessions and keeping lease admission closed until cleanup
  succeeds.

## [3.7.0] - 2026-11-15

### Changed
- Require each eligible local session to confirm the Windows Prepare dialog
  before eviction; declining, timing out, or suppressing the dialog while a
  session remains active aborts Prepare before cleanup. `--no-guard` remains
  the explicit admin bypass.

### Fixed
- Keep AutoAdminLogon disabled for dedicated and hybrid profiles, including
  setup of stations with legacy stored credentials.
- Restrict Release to remote LABUSER RDP sessions, preserve console sessions,
  and defer requested reboots while a physical user remains active.
- Keep Release from signaling machine-wide AppControl while terminating FMU
  Executor sessions and clearing its temporary state on both Station platforms.
- Retry expired-lease Release only after known pre-effect failures; require
  reconciliation after partial cleanup or an unknown operation outcome on both
  Station platforms.
- Restore local instructor sign-in when changing Windows from dedicated to
  hybrid, while preserving the Gateway WinRM account's interactive-logon deny.

## [3.6.0-preview.10] - 2026-11-14

### Changed
- Run each workspace application's ordered close attempts concurrently, with
  an independent bounded deadline per application.

## [3.6.0-preview.9] - 2026-11-13

### Fixed
- Block administrative session release while a reservation or demo lease is active, serializing the cleanup against lease operations.
- Resolve uncertain WinRM operations through the shared operation-status recovery sequence.

### Changed
- Align Windows reservation session preparation, release cleanup, and lease expiration with Linux Station behavior.
- Report physical-lab readiness consistently with Linux Station telemetry.

## [3.6.0-preview.8] - 2026-11-10

### Changed
- Detect active Public Windows network profiles before WinRM configuration and show a targeted, opt-in instruction without changing the system-wide profile.

## [3.6.0-preview.7] - 2026-11-10

### Fixed
- Normalize full-length IPv4 and IPv6 prefixes when verifying Gateway firewall scopes, since Windows may report them as bare host addresses.
- Disable conflicting inbound firewall rules by name to avoid failures when Windows returns rules from the active policy store.
- Preserve quoted WinRM boolean values when falling back to the Windows PowerShell 5.1 `winrm` command.
- Load the protected RemoteApp workspace store from the setup wizard before configuring RemoteApp workspaces.

### Changed
- Refresh the bundled FMU Executor 0.3.10 source snapshot.

## [3.6.0-preview.6] - 2026-11-09

### Fixed
- Allow Gateway WinRM HTTPS by source IP and port without a service filter, which blocked inbound TCP connections on the deployed Windows Station.

## [3.6.0-preview.5] - 2026-11-08

### Fixed
- Keep modal dialogs and their owning application visible until the dialog closes, preventing a tab change from leaving an app disabled behind another tab.
- Restore keyboard focus to the selected embedded application when switching workspace tabs.

### Changed
- Enable mixed-DPI hosting for the workspace content panel and report DPI-awareness changes observed after embedding application windows.

## [3.6.0-preview.4] - 2026-11-08

### Added
- Allow workspace manifests and the editor to identify the executable that owns the real application window when a launcher starts a separate process.

### Fixed
- Ignore launcher splash/helper windows while waiting for the main window, track application popups, and restore minimized main windows when selecting a workspace tab.

### Changed
- Set the default per-application workspace startup timeout to 60 seconds. The wait ends as soon as the matching window appears.

## [3.6.0-preview.3] - 2026-11-07

### Added
- Replace the fixed dual-app Remote App mode with protected, manifest-driven workspaces for two to five applications, including a workspace editor and local launch/test flow.

### Fixed
- Track windows delegated to existing application processes and attach windows created after startup so browser windows remain inside their workspace tabs.
- Hide application windows before cross-process reparenting to avoid startup stalls with applications such as PuTTY.
- Start frozen FMU Executor workers from the runtime directory and transfer their pipes into isolated processes without opening the parent service process.
- Report FMU extraction-directory permission errors immediately instead of letting frozen AppContainer workers retry them as name collisions.

### Changed
- Store LABUSER autologon credentials in the Windows LSA secret store and remove the plaintext Winlogon password value.
- Require separate Gateway source scopes for RDP and WinRM, disable matching generic inbound rules, and report whether the scoped firewall rules remain active.
- Apply per-user shell, Task Manager, Control Panel, Run, and Explorer drive restrictions to LABUSER in the dedicated station profile.
- Replace the two-application RemoteApp container with a protected, manifest-driven workspace for up to five applications; preserve the existing single-application launch mode.
- Update the separately packaged FMU Executor runtime to 0.3.10.
- Grant standard lab users read access to saved workspace manifests while keeping workspace editing administrative.
- Align the Lab Station UI and reported agent version with the 3.6.0 executable metadata.

## [3.6.0-preview.2] - 2026-10-09

### Added
- Added persistent reservation-scoped FMU job history and results in a protected ProgramData directory.
- Bundled FMU Executor 0.2.1 with cancellable single jobs, bounded batches, and retained results.

### Changed
- Updated the bundled standalone FMU Executor snapshot to shared release 0.2.1.

## [3.6.0-preview.1] - 2026-10-09

### Added
- Added durable Windows reservation leases and dispatcher handling for the current Gateway station lifecycle.
- Added shared Gateway station contract schemas and parity fixtures for Windows and Linux agents.

### Changed
- Updated the bundled standalone FMU Executor to the shared 0.1.1 source release.
- Set the LabStation executable's file and product version to 3.6.0.

## [3.5.14] - 2026-10-18

### Fixed
- Prevent startup errors when AppControl's AutoHotkey window is already hidden.

## [3.5.13] - 2026-10-18

### Fixed
- Hide AppControl's AutoHotkey main window while it waits for and manages the RemoteApp target.

## [3.5.12] - 2026-10-09

### Fixed
- Set the LabStation executable's file and product version to 3.5.12.

### Changed
- Align the SignPath artifact configuration with the signed release executables and remove the obsolete Ahk2Exe source submodule.

## [3.5.11] - 2026-10-09

### Changed
- The release ZIP now includes a standalone FMU Executor with its private
  Python interpreter and dependencies, removing the need to install Python on
  the station. FMU model files still need to be provisioned separately.

## [3.5.10] - 2026-10-09

### Fixed
- The release ZIP now includes the optional FMU Executor runtime source,
  requirements, and guide asset. Python itself and its dependencies still
  require station provisioning; local FMU model data and tests are excluded.

## [3.5.9] - 2026-10-09

### Fixed
- Hardened FMU session startup and output lookup when instantiation fails or
  model metadata is unavailable.
- Tightened station JSON number parsing and added regression coverage for
  valid and malformed number forms.

### Changed
- Updated the optional FMU Executor FastAPI and Uvicorn requirement ranges.
- Updated the Windows release toolchain to AutoHotkey v2.0.29.

### Documentation
- Reorganized the public documentation and aligned command-queue, status,
  WinRM, hybrid-operation, build, and AppControl guidance with the current
  contracts.

## [3.5.8] - 2026-09-27

### Fixed
- `release-session` now treats an already logged-off lab user as a successful,
  idempotent release while preserving failures from the actual logoff process.

## [3.5.7] - 2026-09-27

### Changed
- Split Wake-on-LAN readiness from physical-lab and FMU readiness so Gateway
  availability decisions can use each capability independently.

## [3.5.6] - 2026-09-26

### Fixed
- Power shutdown and hibernate commands now publish telemetry immediately,
  so Lab Gateway can display the latest power action for both direct and
  queued commands.

## [3.5.4] - 2026-09-25

### Added
- Added typed hybrid-session telemetry distinguishing active LABUSER sessions,
  remote LABUSER sessions, local users, remote users, mixed sessions, and
  unavailable session queries.

### Changed
- Lab Gateway and Marketplace can now report LABUSER occupancy consistently,
  including remote reservation and demo sessions.
- Lab Manager operations now shows `Active session` with an accessible
  session-kind tooltip.

## [3.5.3] - 2026-09-25

### Changed
- AppControl is now launched by Guacamole Remote App for both dedicated and
  hybrid stations; the setup wizard no longer registers it in Windows Run.
- Setup removes the legacy `LabStationAppControl` Run entry and reports it as
  configuration drift without scheduling a recovery reboot.
- Status and heartbeat schemas are now version `2.0.0` because the obsolete
  AppControl autostart field was removed.

## [3.5.2] - 2026-09-24

### Added
- Added cooperative AppControl close coordination for `prepare-session` and
  `release-session`, including presence, request, result, timeout, and stale
  marker handling.

### Changed
- Reservation cleanup now asks the interactive controller to close the
  configured application normally instead of force-killing AppControl.
- Extended station status, heartbeat, diagnostics, and test coverage for the
  current Lab Gateway operations contract.

## [3.5.1] - 2026-09-11

### Fixed
- WinRM HTTPS certificates now encode station IPv4 addresses as `IPAddress`
  SAN entries instead of `DNS` names. Existing certificates with the legacy
  encoding are regenerated during WinRM configuration.

## [3.5.0] - 2026-09-08

### Changed
- Hardened WinRM readiness checks and Wake-on-LAN/NIC diagnostics across
  Windows 10 and Windows 11, including disconnected and unsupported adapters.
- Made command-line status output safe when the GUI executable has no usable
  console handle.
- Stabilized the AutoHotkey controller smoke test and CI test runner so GUI
  startup is synchronized with the real application lifecycle and failures
  propagate through process exit codes.

## [3.4.1] - 2026-09-08

### Fixed
- Fixed the WinRM status fallback PowerShell syntax so listener checks execute correctly when the structured WSMan query is unavailable.

## [3.4.0] - 2026-09-08

### Fixed
- WinRM listener readiness now reads the structured WSMan listener properties and recognizes `CertificateThumbprint` on Windows 10 and Windows 11, with a compatible textual fallback.

## [3.3.0] - 2026-09-01

### Fixed
- WinRM setup now allows slow first-run operations enough time to complete on clean Windows installations and preserves both stdout and stderr in failure diagnostics.
- Background service task installation now uses the native ScheduledTasks cmdlets with separate executable, arguments, and working directory fields, including paths containing spaces or apostrophes.
- Security-policy diagnostics no longer pass shell-redirection tokens to `secedit` as native command arguments.

## [3.2.0] - 2026-08-13

### Added
- FMU executor integration with the Lab Gateway operations contract, including fixed private routes and safer binary metadata handling.
- Lab Station integration-contract coverage for gateway operations, telemetry, WinRM credentials, and FMU execution.

### Changed
- Telemetry now includes station MAC information and the FMU executor uses access credentials outside request URLs.
- Documentation and PowerShell 5.1 guidance were refreshed for the current gateway/station workflow.

### Fixed
- Gateway-facing FMU and station operation payloads now serialize consistently with the current backend contract.

## [3.1.0] - 2026-06-19

### Fixed
- WinRM setup now avoids the missing `WSMan:\localhost\Service\Auth\NTLM` path on Windows 11 and configures service auth through supported settings.
- Remote Desktop Users cleanup now preserves the local `LABUSER` account even when Windows reports it as `COMPUTER\LABUSER`.
- The System Status checking indicator is cleared if diagnostics stop before a final status chip is written.

## [3.0.9] - 2026-06-19

### Changed
- Setup wizard now makes Remote Desktop Users membership explicit for `LABUSER` and offers an optional background service install/start step.
- The control panel now shows an active refreshing state while diagnostics are running.

### Fixed
- WinRM setup now handles Public network profiles before enabling remoting firewall rules.
- Compiled background service installation now registers the compiled `LabStation.exe service-loop` command.

## [3.0.8] - 2026-06-19

### Fixed
- Lab Station Panel no longer leaves the tray icon in an unusable state after minimize/restore/close.
- The desktop GUI now refreshes status reliably after opening and avoids permanent loading placeholders when diagnostics are slow.
- Background service status now uses the correct scheduled task path and shows concise UI labels instead of raw scheduler errors.

## [3.0.7] - 2026-06-19

### Changed
- Setup wizard now runs account setup before autostart, followed by RemoteApp, WinRM, Wake-on-LAN, and diagnostics.

### Fixed
- Setup wizard now logs each step, skipped action, failure, and thrown exception, and failure dialogs point to `labstation.log`.

## [3.0.6] - 2026-06-19

### Fixed
- PowerShell command capture now uses a temporary command wrapper with correct Windows quoting, so setup verification can see real stdout/stderr.
- Hybrid setup validates `LABUSER` with `net user` fallback and logs concrete account/WinRM setup errors.

## [3.0.5] - 2026-06-19

### Fixed
- Restoring the Lab Station GUI from tray no longer reads a non-existent `Gui.Visible` property.

## [3.0.4] - 2026-06-19

### Fixed
- WinRM setup now uses 64-bit PowerShell, fallback local-user/group commands, and post-configuration readiness validation before reporting success.
- Hybrid autostart now fails clearly when `LABUSER` does not exist instead of writing a misleading conditional autostart entry.
- Account setup now verifies `LABUSER` exists before showing generated credentials.
- Diagnostics now resolve localized Remote Desktop Users membership by SID and track the selected station profile.

## [3.0.3] - 2026-06-19

### Added
- Setup wizard now configures WinRM for dedicated and hybrid stations, including the station-side Lab Gateway service account and readiness diagnostics.
- `LabStation.exe winrm configure|status` command for repeatable WinRM setup and inspection.

### Changed
- Lab Station and LabStationPanel build versions updated to 3.0.3.

## [3.0.0] - 2025-11-21

### Added
- Lab Station service loop with command queue, telemetry publishing, and status/heartbeat export (`status-json`, `service-loop`, tray UI).
- Session lifecycle helpers (`session guard`, `prepare-session`, `release-session`) with audit logging to JSONL and service-state.ini.
- Power management surface (`power shutdown|hibernate`) with wake validation/repair plus recovery safegaurd reboot command.
- Setup wizard split for pure server vs hybrid mode, account management helpers, energy audit reporting, and tray menu shortcuts.
- CI release flow now builds and publishes `LabStation.exe` and includes `WindowSpy.exe` alongside the controller artifact.
- Documentation refreshed in English for gateway UI, hybrid operations, telemetry consumption, WoL BIOS playbook, power controls, and WinRM contract.

## [2.4.0] - 2025-11-19

### Added
- `tests/ArgumentParsingTests.ahk` regression suite that runs through common and Guacamole-specific CLI permutations.
- GitHub Actions matrix (`tests.yml`) executes the parser suite on every push/pr to `main` for Windows coverage.

### Fixed
- Preserves quoting when reconstructing commands split by Guacamole or cmd.exe before adding kiosk flags or custom close options.
- Rejects malformed `@close-coords` mixes and ensures tab-title quotes survive trimming in dual mode.

## [2.3.0] - 2025-xx-xx
- Refer to the `v2.3` tag for historical details.

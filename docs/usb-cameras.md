# Cameras for physical laboratories

Lab Station can serve USB cameras and relay IP cameras over private RTSP.
Lab Gateway pulls the profiles and sends video to the reserved user's browser.
The camera task runs under Local Service and starts with Windows. It opens
the source on demand and releases it after the last reader disconnects.

## USB camera

Obtain trusted standalone executables for MediaMTX 1.21.4 and FFmpeg with
DirectShow and libx264 support. Store them in an administrator-controlled
directory. Open an elevated PowerShell in the Lab Station installation.

```powershell
& .\LabStation.exe camera devices '--ffmpeg=C:\CameraTools\ffmpeg.exe'
& .\LabStation.exe camera configure workbench '--device=USB Camera' `
  '--gateway-address=https://lab.example.edu' `
  '--mediamtx=C:\CameraTools\mediamtx.exe' '--ffmpeg=C:\CameraTools\ffmpeg.exe'
& .\LabStation.exe camera status workbench
```

Use the DirectShow name printed by `camera devices`. Camera setup reuses the
Gateway HTTPS origin saved by the firewall
wizard; pass `--gateway-address` to set or override it. The station reads the
camera relay source from Gateway's trusted network document and uses the
observed Station IP if it is assigned locally. If discovery cannot determine
either address, setup asks for that value. Use `--station-ip` to choose another
private address for RTSP and `--gateway-ip` for the source this Station actually
sees, for example behind NAT. Pass both flags for manual non-interactive setup.
The installer copies the executables and generates a new password for this
camera. It restricts the RTSP firewall rule to the configured station and
Gateway addresses. Keep this connection on the private lab network or a VPN.

The generated `gateway-source.yml` contains the Gateway read credential. Keep
the Station mapped to the lab in Operations and establish its configured
WinRM HTTPS or SSH management connection. In **Lab Manager → Cameras**, select
the lab, choose the Station camera and click **Import and assign**. Lab Manager
transfers the source over the remote management channel and registers it in the
Gateway relay without sending the credential to the browser. Choose a unique
camera ID across the Gateway and use a different `--port=8555` for another
camera on the same station.

The managed camera serves H.264 at 640 × 360, 10 fps and up to 350 kbit/s by
default. Set `--width`, `--height`, `--fps` and `--kbps` during configuration
to tune this profile. Use `camera stop <id>` to stop it and disable startup,
`camera start <id>` to restore startup, or `camera remove <id>` to remove the
task, firewall rule, copied programs and credentials. To change the device,
profile or binaries, remove and configure the camera again, then use **Import
and assign** to refresh the Gateway source.

Verify a genuine USB camera from a test reservation, under the task's Local
Service account and with the desktop preview closed. The device must be
available to that account without a user signed in. Task status reports the
server state. Successful playback confirms capture and network reachability.
Verify that folding the panel releases the device after the idle delays.

## IP camera on the station's private network

The station must be able to reach the camera's RTSP port, for example through
a second network adapter or a VLAN. The Gateway connects to the station's
address on the Gateway-facing network. This setup does not require routing
traffic between the two networks.

Save the camera's low profile RTSP URL on one line in a protected UTF-8 file,
for example `camera-low.url`. Use the camera's private IPv4 address and
percent-encode special characters in any username or password. If the camera
offers both profiles, save the high profile URL in a second file. Configure
the camera for H.264 with 8-bit 4:2:0 and no B-frames. The station forwards
the original video, so set resolution, FPS and bitrate on the camera.

```powershell
& .\LabStation.exe camera configure-ip bench-ip `
  '--source-file=C:\CameraTools\camera-low.url' `
  '--high-source-file=C:\CameraTools\camera-high.url' `
  '--gateway-address=https://lab.example.edu' `
  '--mediamtx=C:\CameraTools\mediamtx.exe' '--port=8555'
```

Omit `--high-source-file` for one profile. If using RTSPS with a
self-signed certificate, supply its verified SHA-256 fingerprint as
64 hexadecimal digits in `--source-fingerprint`. This mode needs only
MediaMTX. The task listens on the selected Station IP and restricts reads to the
discovered or manually supplied Gateway source IP and credential.

Use the same `camera status`, `start`, `stop` and `remove` commands as for USB.
In **Lab Manager → Cameras**, select the lab and click **Import and assign**
beside `bench-ip`. Lab Manager registers the exported station endpoint and
reader credential in the Gateway relay. The original camera URLs stay in
protected files on the station.

- [Lab Gateway camera workflow](https://github.com/DecentraLabsCom/Lab-Gateway/blob/main/docs/workflows/physical-lab-cameras.md)
- [FFmpeg DirectShow devices](https://ffmpeg.org/ffmpeg-devices.html#dshow)

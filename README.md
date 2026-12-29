<div align="center">

# DragonSync iOS

  [![Join TestFlight Beta](https://img.shields.io/badge/TestFlight-Join-blue.svg?style=f&logo=apple)](https://testflight.apple.com/join/1PGR3fyX) [![Latest Release](https://img.shields.io/github/v/release/Root-Down-Digital/DragonSync-iOS?label=Version)](https://github.com/Root-Down-Digital/DragonSync-iOS/releases/latest)

  <img src="https://github.com/user-attachments/assets/d21ab909-7dba-4b42-8996-a741248e9223" width="70%" alt="DragonSync Logo">


**Professional drone and aircraft detection and analysis for iOS/macOS** 

Remote/Drone ID • ADS-B • FPV Detection • Encrypted Drone ID • Spoofing & Randomization Sniffers



Works with the WarDragon Pro out of the box

[Get Started](#installation) • [What It Detects](#what-it-detects) • [In-Action](#in-action) • [App Guide](#app-guide) • [Integrations](#integrations) • [Legal](#legal-disclaimer)

</div>

> [!NOTE]
> Due to time and monetary constraints, TestFlight build has expired. The ESP32 firmware works as a standalone RID detector. Open an issue if you’d like to see this project back in development. And if you find my work useful, please consider buying me a coffee to support it going forward. 

---



## What It Detects


<img width="839" height="912" alt="screen1" src="https://github.com/user-attachments/assets/79b98235-36da-4adc-9b5a-3acb83d74622" />


<table>
<tr>
  <td align="center"><img src="https://github.com/user-attachments/assets/53bea64a-08ef-492a-8468-6b0ccb93105b" width="100%" alt="Detection interface" /></td>
  <td align="center"><img src="https://github.com/user-attachments/assets/4076f0c2-5cd0-43e5-9194-52c655006df7" width="100%" alt="Signal analysis" /></td>
  
  <td align="center"><img src="https://github.com/user-attachments/assets/27674677-25f3-4ca8-be47-509ee5dba69e" width="100%" alt="914C869C-2EAA-47D2-AA86-0DB41CF0EE74" /></td>
</tr>
<tr>
<td colspan="3">

**Remote ID Broadcasts**
- WiFi 2.4GHz and 5GHz transmissions
- Bluetooth Low Energy advertisements
- SDR-based RF decoding (ANTSDR)
- Live position, altitude, speed, heading
- Pilot and home point locations, FAA lookup

**ADS-B Aircraft**
- 1090MHz Mode S transponders
- Real-time aircraft tracking
- Flight number, altitude, speed
- Supply your own or use OpenSky

**Encrypted Drones (DJI Ocusync)**
- RSSI-based distance estimation
- Reads unencrypted elements of RID

**FPV Video Transmitters**
- 5.8GHz analog video detection
- RX5808 receiver integration
- Channel and frequency identification
- Signal strength ring map markers

**Threats and Anomalies**
- Spoof detection via signal analysis
- Position consistency validation
- Flight physics anomaly detection
- MAC randomization detection

</td>
</tr>
</table>

---

## In Action

### Portable
![image](https://github.com/user-attachments/assets/5b4113a0-e227-4a0e-ba83-a761a09a9d1b)

**Features**
- **Live Map View** - All detections on unified map with color-coded markers
- **Detection Details** - Full telemetry: position, altitude, speed, heading, manufacturer & more
- **FAA Registry Lookup** - Real-time drone registration data with operator info
- **History & Analysis** - Search, filter, export encounters (KML, CSV). Data is stored securely in iOS Keychain (TAK) and the app uses SwiftData. 
- **System Monitoring** - CPU, memory, temperature, GPS, ANTSDR sensors
- **Proximity & System Alerts** - Configurable distance thresholds with notifications. Memory and temperature alert triggers. 

<table>
<tr>
<td width="50%">
  <img src="https://github.com/user-attachments/assets/f1395931-c5f0-4812-9ce2-fa997ebc3a05" width="100%">
</td>
<td width="50%">
<img width="860" height="777" alt="screen2" src="https://github.com/user-attachments/assets/97aaccdf-cf47-4802-93ca-f4d8111c8a28" />
</td>
</tr>
<tr>
<td width="50%">
  <img src="https://github.com/user-attachments/assets/816debe7-6c05-4c7a-9e88-14a6a4f0989a" width="100%">
</td>
<td width="50%">
  
  

  
  ![EF03E9CF-B175-4B55-BCDE-B6B65A9032A4_4_5005_c](https://github.com/user-attachments/assets/5ee6bb15-584e-4724-bf26-4e6f45e77980) 
  
  <img src="https://github.com/user-attachments/assets/3c5165f1-4177-4934-8a79-4196f3824ba3" width="100%">
  
</td>
</tr>
</table>

---

## App Guide

The numbers on each screenshot match the list next to it. The drones and aircraft in the screenshots are sample data.

### Connection

The app receives detections only while the switch under **Settings** → **Connection** says **Active**.

<table>
<tr>
<td width="45%"><img src="docs/images/connection.jpg" width="100%" alt="Connection settings with four numbered controls"></td>
<td>

1. The status line shows **Connected**, **Listening...** or **Disconnected**.
2. **Mode** sets how the app receives data. **Multicast** listens for the messages DragonSync sends to your whole network. **Direct ZMQ** connects to the kit itself.
3. The host is your kit's address in **Direct ZMQ** mode. In **Multicast** mode it is the multicast address, which is `239.2.3.1` by default. The clock button lists hosts you used before.
4. The switch starts and stops listening. Turn it off before you change the mode or the host.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/preferences.jpg" width="100%" alt="Preferences settings with three numbered switches"></td>
<td>

1. **Auto Spoof Detection** checks each drone for signs that its position is faked.
2. **Keep Screen On** stops the phone from locking itself while the app is open.
3. **Persist Drone Detections** keeps drones in the list until you clear them. When it is off, a drone leaves the list after 60 seconds without a message.

</td>
</tr>
</table>

### Dashboard

<table>
<tr>
<td width="45%"><img src="docs/images/dashboard-top.jpg" width="100%" alt="Top of the Dashboard tab with three numbered cards"></td>
<td>

1. **SYSTEM STATUS** shows the kit's processor load, memory and temperature. It says **OFFLINE** when no status message has arrived for 5 minutes.
2. **ACTIVE DRONES** counts the drones in the list. It also counts how many look spoofed, how many are nearby (stronger than -70 dBm) and how many are FPV video signals.
3. **ADS-B AIRCRAFT** counts the aircraft and lists some of them.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/dashboard-bottom.jpg" width="100%" alt="Bottom of the Dashboard tab with two numbered cards"></td>
<td>

4. **SDR STATUS** shows the temperatures of the ANTSDR radio in the kit.
5. **WARNINGS** lists high processor load, memory and temperatures, nearby drones, spoofed signals and low-flying aircraft.

</td>
</tr>
</table>

### Detections

<table>
<tr>
<td width="45%"><img src="docs/images/detections.jpg" width="100%" alt="Detections tab with seven numbered controls"></td>
<td>

1. The map button opens the full map.
2. The **…** menu holds **Clear Drones**, **Stop Drone Tracking** and **Delete All History**. The first two empty the list and keep the history. A drone that is still sending comes back.
3. **Drones**, **Aircraft** and **Both** choose what the tab shows. They appear when the app has at least one of each.
4. **TIME RANGE** sets the period the two charts cover, from 6 minutes to 24 hours. The charts begin when you start the app.
5. **OVERVIEW** counts the current detections.
6. The first four buttons show or hide drones, flight paths, pilots and home points on the small map. The last one centers the map.
7. **Tap to view full map** opens the full map.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/drone-row.jpg" width="100%" alt="A drone in the list with its status dot and row numbered"><br><br><img src="docs/images/drone-swipe.jpg" width="100%" alt="A drone row swiped to the left with Stop and Delete numbered"></td>
<td>

Scroll down to see the list of drones.

1. The dot shows the signal strength. It is green above -60 dBm, yellow above -80 dBm and red below that. After 30 seconds without a message it turns yellow, and after 2 minutes it turns gray.
2. Tap the row to open the drone's details. Press and hold it for **Stop Tracking** and **Delete from History**.
3. Swipe the row to the left and tap **Stop** to ignore the drone. The app keeps its history but drops every new message from it, even after a restart. To undo this, open the drone in **History** and choose **…** → **Resume Tracking**.
4. **Delete** asks you to confirm, then removes the drone and its history. A full swipe does the same. A drone that is still sending comes back as a new detection.

</td>
</tr>
</table>

### Full Map

<table>
<tr>
<td width="45%"><img src="docs/images/map.jpg" width="100%" alt="Full map with four numbered controls"></td>
<td>

1. **Drones**, **Paths**, **Pilot** and **Home** show or hide each kind of marker.
2. **Map** switches between **Standard**, **Hybrid** and **Satellite**.
3. **Fit** zooms the map to show every target.
4. The counter shows how many targets there are. Tap it to close the map.

</td>
</tr>
</table>

### Drone Details

<table>
<tr>
<td width="45%"><img src="docs/images/drone-details.jpg" width="100%" alt="Drone details with five numbered parts"></td>
<td>

1. The map button changes the map style.
2. **Drone Only** hides the pilot and takeoff markers. **Show All** brings them back.
3. **Hide Path** hides the flight path.
4. **FAA Lookup** looks up the drone in the FAA's public database. It needs an internet connection.
5. **Location Details** changes as messages arrive. Scroll down for path statistics, signal information and the raw message.

</td>
</tr>
</table>

### Status

<table>
<tr>
<td width="45%"><img src="docs/images/status.jpg" width="100%" alt="Status tab with three numbered parts"></td>
<td>

1. **SYSTEM CONNECTION** shows whether the kit is sending status messages and when the last one arrived.
2. The card shows the kit's name, uptime, temperatures, memory and disk. Scroll down for its location.
3. The trash button clears the status messages.

</td>
</tr>
</table>

### History

<table>
<tr>
<td width="45%"><img src="docs/images/history.jpg" width="100%" alt="History tab with four numbered controls"></td>
<td>

1. The filter button sorts the list by **Last Seen**, **First Seen**, **Max Altitude** or **Max Speed**. It also holds **Delete All**.
2. The share button exports the history as a CSV file, which opens in a spreadsheet.
3. **Aircraft History** shows the aircraft the app has tracked.
4. Tap a drone to open it. Swipe it to the left to delete it.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/encounter.jpg" width="100%" alt="Encounter Details with four numbered controls"></td>
<td>

1. **FAA** looks up the drone in the FAA's public database.
2. The shield shows whether you marked the drone as **Trusted**, **Unknown** or **Untrusted**.
3. The pencil opens the editor, where you name the drone and choose its trust status.
4. The **…** button opens the menu in the next screenshot.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/encounter-menu.jpg" width="100%" alt="Menu of Encounter Details with three numbered entries"></td>
<td>

5. **Replay Flight** plays the recorded flight on a map.
6. **Export KML** saves the flight as a file for Google Earth.
7. **Delete** removes this drone's history.

</td>
</tr>
</table>

### Alerts

<table>
<tr>
<td width="45%"><img src="docs/images/notifications.jpg" width="100%" alt="Notification settings with two numbered controls"></td>
<td>

1. **Enable Push Notifications** turns on alerts for drones.
2. **Notification Settings** adds alerts about the kit itself. You choose how often they arrive, or pick **Threshold Alerts Only**.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/warnings.jpg" width="100%" alt="System Warnings with its limits, numbered"><br><br><img src="docs/images/proximity.jpg" width="100%" alt="Proximity Warnings and RSSI Threshold, numbered"></td>
<td>

3. **System Warnings** sets the limits for the kit's processor load, memory and temperatures.
4. **Proximity Warnings** alerts you when a drone is close and its signal is getting stronger. You get at most one alert per drone every 10 minutes.
5. **RSSI Threshold** sets how strong the signal must be before a drone counts as close. A value closer to 0 means a stronger signal.

</td>
</tr>
</table>

### Storage and Diagnostics

<table>
<tr>
<td width="45%"><img src="docs/images/storage.jpg" width="100%" alt="Storage settings with two numbered controls"></td>
<td>

1. **Keep Every Point** stores every position the app receives. When you turn it off, you set a limit per drone, and the app permanently deletes the oldest points above it.
2. **Database Management** exports your drones to a backup file, restores a backup and deletes all data.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/diagnostics.jpg" width="100%" alt="Performance settings with three numbered controls"></td>
<td>

1. **Rate Limiting** limits how often the app sends detections to MQTT, TAK and webhooks. The app still shows and stores every detection.
2. **Background Diagnostics Logging** records what the app does while it is in the background.
3. **Background Diagnostics** shows that record. Open it if detection stopped while the phone was locked.

</td>
</tr>
</table>

### Data Connections

<table>
<tr>
<td width="45%"><img src="docs/images/connections.jpg" width="100%" alt="Output and Input settings with five numbered pages"></td>
<td>

The first three pages send detections out. The last two bring aircraft in. A green check mark means the page is turned on.

1. **TAK Server** sends drones to ATAK, WinTAK and iTAK.
2. **MQTT Broker** sends drones to an MQTT server, such as the one Home Assistant uses.
3. **Lattice DAS** sends drones to the Lattice platform.
4. **ADS-B Aircraft** reads aircraft from your own receiver.
5. **OpenSky Network** gets nearby aircraft over the internet, so you need no receiver.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/tak.jpg" width="100%" alt="TAK Server page with four numbered controls"></td>
<td>

1. Turn on **Enable TAK Server**.
2. Enter the address of your TAK server.
3. Choose the **Protocol**, then enter the port your server uses for it.
4. **TLS** also needs a certificate. Enter your username and password under **Certificate Enrollment**, or import a P12 file.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/mqtt.jpg" width="100%" alt="MQTT page with four numbered controls"></td>
<td>

1. Turn on **Enable MQTT**.
2. Enter the address and port of your MQTT server. Turn on **Use TLS/SSL** if the server requires it.
3. Enter a username and password if the server asks for them.
4. The base topic is the first part of every topic the app publishes to. Scroll down for **Home Assistant Discovery** and **Test Connection**.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/lattice.jpg" width="100%" alt="Lattice DAS page with four numbered controls"></td>
<td>

1. Turn on **Enable Lattice Integration**.
2. Choose **Sandbox** for testing or **Production** for live use.
3. Paste your API token.
4. Enter your organization ID and site ID, then tap **Save Configuration** at the bottom of the page.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/adsb.jpg" width="100%" alt="ADS-B Tracking page with four numbered controls"></td>
<td>

1. Turn on **Enable ADS-B Tracking**.
2. Enter the address of the computer that runs readsb, tar1090 or dump1090.
3. Enter the path to its aircraft file. The path must end in `.json`.
4. **Poll Interval** sets how often the app asks for aircraft. Scroll down for filters and **Test Connection**.

</td>
</tr>
<tr>
<td width="45%"><img src="docs/images/webhooks.jpg" width="100%" alt="Webhooks page with two numbered parts"></td>
<td>

Webhooks have their own switch, **Enable Webhooks**, in **Settings**. The **Webhook Services** row appears when it is on.

1. **Enable Webhooks** turns all webhooks on or off.
2. **Event Types** chooses what is sent. Scroll down and tap **Add Webhook Service** to add Discord, Matrix, IFTTT, MQTT or your own address.

</td>
</tr>
</table>

---

## Integrations

**Push Detection Data To:**
- **MQTT** - Home Assistant auto-discovery, TLS support, QoS 0-2
- **TAK/ATAK** - CoT XML via multicast/TCP/TLS with iOS Keychain .p12
- **Lattice DAS** - Structured detection reports to Lattice platform
- **Webhooks** - Discord, Slack, custom HTTP POST with event filtering

**Receive Data From:**
- **ZMQ** - Ports 4224 (detections, droneid-go unified output — falls back to legacy zmq_decoder.py) and 4225 (system status from `wardragon_monitor`)
- **Multicast CoT** - 239.2.3.1:6969 from DragonSync.py wrapper
- **ADS-B** - readsb, tar1090, dump1090 JSON feeds and [OpenSky Network](https://opensky-network.org)
- **Background Mode** - Continuous monitoring with local notifications


---

> **Android & Linux users:** See [DragonSync KMP](https://github.com/Root-Down-Digital/dragonsync-kmp) for the cross-platform version targeting Android and Linux desktop.

---


# Installation

## Hardware Options

| Setup | Time | WiFi RID | BT RID | SDR | FPV | Best For |
|-------|------|----------|--------|-----|-----|----------|
| **WarDragon Pro** | 30 sec | ✓ | ✓ | ✓ | ✓ | Full-spectrum deployment |
| **Drag0net ESP32** | 15 min | ✓ 2.4GHz | ✗ | ✗ | ✗ | Portable WiFi RID only |
| **Custom Build** | 60 min | ✓ | ✓ | ✓ | ✓ | DIY / maximum control |

---



- New default backend: **[droneid-go](https://github.com/alphafox02/droneid-go)** — single Go binary (`zmq-decoder` systemd service) that replaces the old `wifi_receiver` + `sniffle` + `zmq_decoder.py` Python pipeline. Same wire port (4224), richer JSON (adds `transport`, `frequency_mhz`, `Frequency Message`, `Auth Message`, area beacons, full ASTM accuracy fields).
- Existing legacy installs (`DroneID` + `DragonSync` 3-process pipeline) still work — the iOS parser supports both. Run `setup.sh --legacy` to install that path.
- For new kits: `git pull` in `droneid-go` and `DragonSync`. (`DroneID` and `Sniffle` Python clones are no longer required.)
- Multicast/`dragonsync.py` is not a requirement for FPV. Run `fpv_mdn_receiver.py` from the `DroneID` repo if you need FPV detection.

## Option 1: WarDragon Pro (Powerful)

Pre-configured system with ANTSDR E200, WiFi/BT, GPS hardware


**Quick Start:**
1. Power on device
2. Connect iOS device to same network
3. App → Settings → ZMQ → Enter WarDragon IP
4. Start monitoring

**Troubleshooting:**

No Network Connection/Data: 

- Ensure iOS app permission granted in Settings > Apps > DragonSync > Network
- Multicast: Toggle the connect button if first launch, needs to request permissions.

RSSI rings not showing for encrypted/fpv:

- Needs GPS data for the host in Status from `wardragonmonitor.py`
   - Ensure iOS app permission granted in Settings > Apps > DragonSync > Location 

System Status: 

A. In prior versions `wardragon_monitor.py` ***requires GPS lock*** (use `--static_gps` flag or wait for lock) to send data. 

B. ***SDR temps*** require DJI firmware on ANTSDR (UHD firmware won't report temps)

---

## Option 2: Drag0net ESP32 (Portable) [Firmware](https://github.com/Root-Down-Digital/DragonSync-iOS/tree/main/Util)

ESP32-C3/S3 (with optional mesh integration) for standalone WiFi RID detection

**Automated Flash:**
```bash
curl -fsSL https://raw.githubusercontent.com/Root-Down-Digital/DragonSync-iOS/refs/heads/main/Util/setup.sh -o setup.sh
chmod +x setup.sh && ./setup.sh
# Select option 4 (ESP32-C3) or 5 (ESP32-S3)
```

**Connect to Device:**
- SSID: `Dr4g0net`
- Password: `wardragon1234`
- IP Address: `192.168.4.1`
- App Settings → ZMQ IP: `192.168.4.1`
- Web UI: Navigate to `192.168.4.1` in browser

**Manual Flash:** [Download firmware](https://github.com/Root-Down-Digital/DragonSync-iOS/tree/main/Util)
```bash
esptool.py --chip auto --port /dev/YOUR_PORT --baud 115200 \
  --before default_reset --after hard_reset write_flash -z \
  --flash_mode dio --flash_freq 80m --flash_size detect \
  0x10000 firmware.bin
```

---

## Option 3: Custom Build (Full Features)

Complete detection stack with all protocols. Default install uses **droneid-go** — a single Go binary that replaces the old `wifi_receiver.py` + `sniffle` + `zmq_decoder.py` Python pipeline. The iOS app is fully compatible with both backends.

**Hardware Requirements:**
- Dual-band WiFi adapter (2.4/5GHz, monitor-mode capable)
- Sniffle-compatible BLE dongle (nRF52840 or Sonoff CC2652P, pre-flashed with Sniffle firmware)
- Optional: DragonSDR / ANTSDR E200 (DJI DroneID), GPS module, RX5808 (FPV)

**Automated Install (droneid-go default):**
```bash
curl -fsSL https://raw.githubusercontent.com/Root-Down-Digital/DragonSync-iOS/refs/heads/main/Util/setup.sh -o setup.sh
chmod +x setup.sh && ./setup.sh           # droneid-go install (recommended)
# or, to install the legacy 3-process Python pipeline:
./setup.sh --legacy
```

<details>
<summary>Manual Installation Steps</summary>

**Default — droneid-go (Linux x86_64 / ARM64):**
```bash
sudo apt update
sudo apt install -y libpcap0.8 libzmq5 git
cd /home/dragon/WarDragon
git clone https://github.com/alphafox02/droneid-go.git
cd droneid-go
sudo ./install.sh
```

The installer:
- Drops the binary at `/home/dragon/WarDragon/droneid-go/droneid`
- Stops/disables legacy `wifi-receiver` and `sniff-receiver` services
- Installs and enables a `zmq-decoder` systemd service that publishes unified JSON on `tcp://*:4224`
- Health probe: `./droneid-check.sh`

DragonSync still handles multicast CoT / TAK / MQTT fan-out:
```bash
git clone https://github.com/alphafox02/DragonSync.git
cd DragonSync && pip install -r requirements.txt
```

**Legacy — Python 3-process pipeline (use only if you need it):**
```bash
sudo apt install -y python3 python3-pip git gpsd gpsd-clients lm-sensors
git clone https://github.com/alphafox02/DroneID.git
git clone https://github.com/alphafox02/DragonSync.git
cd DroneID && git submodule update --init && ./setup.sh
```

**macOS:** droneid-go ships Linux binaries only. Install on a Linux host (WarDragon kit / Pi). Use macOS for the iOS app build only.

**Windows:** Use WSL2.
</details>

**Run Detection Stack — droneid-go (default):**
```bash
# Single service, all sources unified on tcp://*:4224
sudo systemctl status zmq-decoder
sudo journalctl -u zmq-decoder -f

# Manual run with everything enabled (WiFi 5GHz hop + native BLE + ESP32 UART + DJI DroneID)
sudo /home/dragon/WarDragon/droneid-go/droneid \
    -g -ble auto -uart /dev/esp0 -dji 127.0.0.1:4221 \
    -z -zmqsetting 0.0.0.0:4224

# System health monitor (separate from drone telemetry)
cd DragonSync
python3 wardragon_monitor.py --zmq_host 0.0.0.0 --zmq_port 4225 --interval 30

# Optional FPV
cd DroneID && python3 fpv_mdn_receiver.py --serial /dev/ttyFPV --baud 115200 --zmq-port 4226 --stationary --debug
```

<details>
<summary>Run Detection Stack — Legacy 3-process pipeline</summary>

```bash
# Terminal 1 - WiFi RID Receiver
cd DroneID
python3 wifi_receiver.py --interface wlan0 -z --zmqsetting 127.0.0.1:4223

# Terminal 2 - Bluetooth RID Receiver
cd DroneID/Sniffle
python3 python_cli/sniff_receiver.py -l -e -a -z -b 2000000

# Terminal 3 - Decoder (aggregates all sources)
cd DroneID
python3 zmq_decoder.py -z --dji 127.0.0.1:4221 --zmqsetting 0.0.0.0:4224 --zmqclients 127.0.0.1:4222,127.0.0.1:4223,127.0.0.1:4226 -v

# Terminal 4 - System Health Monitor
cd DragonSync
python3 wardragon_monitor.py --zmq_host 0.0.0.0 --zmq_port 4225 --interval 30
```

</details>

**iOS App Configuration:**
- Settings → ZMQ → Host IP address, Port **4224** (telemetry — droneid-go default)
- Advanced → Status Port **4225** (system health from `wardragon_monitor.py`)
- Enable ADS-B, MQTT, TAK, webhooks as needed

The app's parser supports both droneid-go (canonical long-form keys, `transport`, `frequency_mhz`, `Frequency Message`, `Auth Message`, area beacons) and legacy zmq_decoder.py (short-form accuracy keys). No app reconfiguration needed when switching backends.



<img width="736" height="848" alt="63D3EB3E-ACFC-481D-8E17-954FA5F22D40" src="https://github.com/user-attachments/assets/70b2b109-21bd-4de2-a702-7427acb9fc02" />


**Persistence:** droneid-go installs its own `zmq-decoder` systemd unit. For the legacy path, use [DragonSync systemd files](https://github.com/alphafox02/DragonSync/tree/main/services).

---

## System Architecture

```
┌──────────────────────────────────────────────────────┐
│               Detection Sources                      │
│                                                      │
│  WiFi RID (2.4/5GHz) ──┐                             │
│  Bluetooth RID (Sniffle)┤                            │
│  ESP32 UART passthrough ┼──► droneid-go (Go binary)  │
│  DJI DroneID (DragonSDR)┘     unified ZMQ tcp:4224   │
│  FPV Video ─────────── RX5808 + fpv_mdn_receiver     │
│  ESP32 Standalone ──── Drag0net WiFi 2.4GHz          │
└────────────────────┬─────────────────────────────────┘
                     │ JSON Data 
        ┌────────────┴────────────┐
        │                         │
 ┌──────▼────────┐       ┌────────▼────────┐
 │ droneid-go    │       │ DragonSync.py   │
 │ Port 4224     │       │ (wrapper)       │
 │ (JSON)        │       │ Multicast CoT   │
 │ + health      │       │ + MQTT/TAK      │
 └──────┬────────┘       └────────┬────────┘
        │                         │
        └──────────┬──────────────┘
                   │
        ┌──────────▼──────────┐      ┌────────────────┐
        │  DragonSync iOS     │◄─────┤ ADS-B Source   │
        │                     │      │ HTTP JSON      │
        │  ZMQ: 4224, 4225    │      │ readsb/tar1090 │
        │  CoT: 239.2.3.1     │      └────────────────┘
        └──────────┬──────────┘
                   │
        ┌──────────▼──────────┐
        │   Output Channels   │
        │                     │
        │  MQTT               │
        │  TAK/ATAK (CoT)     │
        │  Webhooks           │
        │  Lattice DAS        │
        └─────────────────────┘
```

**Data Flow:**
- **Ingestion**: ZMQ JSON (4224 unified detections from droneid-go, 4225 system status from `wardragon_monitor`), Multicast CoT (239.2.3.1:6969), ADS-B HTTP
- **Processing**: SwiftData persistence, spoof detection, signature analysis, rate limiting
- **Output**: MQTT, TAK/ATAK, Webhooks & Lattice

---

## Command Reference

| Task | Command |
|------|---------|
| **droneid-go (all sources)** | `sudo /home/dragon/WarDragon/droneid-go/droneid -g -ble auto -uart /dev/esp0 -dji 127.0.0.1:4221 -z -zmqsetting 0.0.0.0:4224` |
| **droneid-go health probe** | `/home/dragon/WarDragon/droneid-go/droneid-check.sh` |
| **System Monitor** | `python3 wardragon_monitor.py --zmq_host 0.0.0.0 --zmq_port 4225 --interval 30` |
| **Static GPS** | `python3 wardragon_monitor.py --static_gps 37.7749,-122.4194,10` |
| **WiFi only (droneid-go)** | `sudo droneid -i wlan1 -g -z -v` |
| **BLE only (droneid-go)** | `sudo droneid -ble auto -z -v` |
| **DJI only (droneid-go)** | `droneid -dji 127.0.0.1:4221 -z -v` |
| **FPV Detection** | `python3 fpv_mdn_receiver.py -z --zmqsetting 127.0.0.1:4222` |
| **Legacy WiFi Sniffer** | `python3 wifi_receiver.py --interface wlan0 -z --zmqsetting 127.0.0.1:4223` |
| **Legacy BT Sniffer** | `python3 Sniffle/python_cli/sniff_receiver.py -l -e -a -z -b 2000000` |
| **Legacy Decoder** | `python3 zmq_decoder.py -z --zmqsetting 0.0.0.0:4224 --zmqclients 127.0.0.1:4222,127.0.0.1:4223 -v` |

---

## Connection Protocols

**ZMQ (Recommended)** - Full JSON telemetry with complete detection data
- Port 4224: Drone detections
- Port 4225: System health and status
  
**Multicast CoT** - TAK/ATAK integration with reduced detail
- Address: 239.2.3.1:6969
- Protocol: CoT XML

**ADS-B HTTP** - Aircraft tracking from standard feeds or OpenSky
- Endpoints: readsb, tar1090, dump1090
- OpenSky Network: Use with or without an account

**MQTT** - Publish to Home Assistant or broker
- Formats: JSON, Home Assistant discovery
- TLS and authentication support

---

## Build from Source

```bash
git clone https://github.com/Root-Down-Digital/DragonSync-iOS.git
cd DragonSync-iOS
pod install
```

Open `WarDragon.xcworkspace` in Xcode 15+.

**Requirements:**
- Xcode 15.0 or later
- iOS 17.0+ / macOS 14.0+ deployment target
- CocoaPods for dependencies

---

## Credits & License

This app is not affiliated with DragonOS or cemaxecutor in any official context. I wanted a simple way to interact with the drone capabilities, and easily integrate my ANTSDR. cemaxecuter was instrumental to the development of this project- All credit really should go to him.

**Built on:** [DroneID](https://github.com/alphafox02/DroneID) • [DragonSync](https://github.com/alphafox02/DragonSync) • [Sniffle](https://github.com/nccgroup/Sniffle)

**Third-party frameworks used:** 
```
SwiftyZeroMQ5
CocoaMQTT
CocoaAsyncSocket
Starscream
```

**API Data Sources:**
- faa.gov
- opensky-network.org

**[Privacy Policy](https://github.com/Root-Down-Digital/DragonSync-iOS/blob/main/PRIVACY.md)**

**[MIT License](https://github.com/Root-Down-Digital/DragonSync-iOS/blob/main/LICENSE.md)**

---

## Legal Disclaimer

**READ BEFORE USE**

Nature of This Software

DragonSync iOS is a passive radio frequency monitoring and data visualization application. It receives and displays publicly broadcast Remote ID (RID) transmissions as mandated by FAA 14 CFR Part 89, FCC regulations, and equivalent international standards (EU 2019/945, EASA, etc.). It transmits no signals of any kind.

Remote ID broadcasts are intentionally public by regulatory design. The FAA, FCC, and EASA explicitly require drone operators to continuously broadcast RID data for public safety, airspace awareness, and law enforcement use. Reception and display of these broadcasts is not only legal — it is the intended and stated purpose of the RID mandate.

No Interception. No Decryption. No Transmission.

This application:

- Receives only publicly broadcast, unencrypted radio transmissions
- Does not intercept, decode, or access any private, encrypted, or protected communications
- Does not transmit any RF signals
- Does not interfere with any aircraft, drone, or communications system
- Does not circumvent any security measure or access control
- ADS-B data is similarly public by FAA mandate (14 CFR Part 91.225). ADS-B ground station data provided via OpenSky Network is publicly licensed.

Federal Wiretap Act / ECPA

The Electronic Communications Privacy Act (18 U.S.C. § 2511) explicitly exempts radio communications that are:

- Transmitted using frequencies allocated under Part 15 or Part 97 of FCC rules, or
- Not scrambled, encrypted, or made private by the transmitter, or
- Transmitted for the use of the general public
- Remote ID (WiFi 2.4/5GHz, Bluetooth LE) and ADS-B (1090MHz) fall entirely within these exemptions. No provision of ECPA is implicated by passive receipt of these broadcasts.

User Responsibilities

Users are responsible for:

- Compliance with all applicable local, state, federal, and international laws
- Ensuring any hardware used (SDR, WiFi adapters, Bluetooth sniffers) is operated within licensed parameters
- Not using detection data to harass, track, or harm any individual
- Understanding that laws vary by jurisdiction and may change
- Disclaimer of Warranties and Liability

This software is provided "AS IS" without warranty of any kind, express or implied. The authors, contributors, and maintainers:

- Make no warranty of fitness for any particular purpose
- Accept no liability for damages, legal consequences, or harm arising from use or misuse
- Bear no responsibility for actions taken by users based on data displayed

By using this software, you confirm you have read, understood, and accept these terms in full.

---


> [!NOTE]
> Keep WarDragon and DragonOS updated for optimal compatibility.

> [!CAUTION]
> Use only in compliance with local regulations and laws.

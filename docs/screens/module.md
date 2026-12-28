# Module and server

Settings that are stored in the OVMS module or on the PyOVMS server, not in the app. All screens:
[overview](README.md).

> **Careful:** some of these settings decide how the module gets online. A wrong value can make it
> unreachable, and you then need to connect to it near the car. Change only what you know, and one
> thing at a time.

## Module Configuration

<p>
  <img src="../images/module-configuration.webp" width="230" alt="List of the module's settings pages">
</p>

Open *More* → *Module Configuration*. The pages apply to the active vehicle and need a connection to
it.

| Page | What it is for |
| --- | --- |
| [*WiFi*](#wifi) | the networks the module uses and offers |
| [*Cellular*](#cellular) | SIM card, mobile data, GPS |
| [*Time & Time Zone*](#time--time-zone) | the module's clock |
| [*Autostart*](#autostart) | what starts with the module |
| [*Vehicle*](#vehicle) | car model, PIN, 12 V monitoring, power saving |
| [*Server connection*](#server-connection), [*V2 server*](#v2-server) | the connection to your server |
| [*Notifications & Logging*](#notifications--logging) | when the car sends alerts and reports |
| [*Pushover*](#pushover) | messages through the Pushover service |
| [*System Log*](#system-log), [*Live Log*](#live-log) | logs for troubleshooting |
| [*Locations*](#locations) | places that trigger an action |
| [*Web Server*](#web-server) | the module's web interface |
| [*Module Password*](#module-password) | change the password |
| [*Diagnostics*](#diagnostics) | status and restart |
| [*Firmware Update*](#firmware-update) | update the module |
| [*Configuration Parameters*](#configuration-parameters) | every setting, for experts |

**How the pages work**

- A value in italics is the module's default. Clear a field to go back to it.
- Passwords are never shown. Leave the field empty to keep the current one.
- *applies at the next restart* (marked **↻** below): the page offers to restart the module after
  saving.
- Pull down to read the settings again. If the module does not answer, it may be asleep or out of
  coverage.
- Some settings exist only in the original firmware (**original**) or only in the fork by
  Crash_Override (**fork**). The app shows those that match your module.
- Through a V2 server, text values can only be read.

## WiFi

*Now* shows how the module is connected. Below it are the networks it offers itself (*Access Points*)
and the ones it joins (*Known Networks*). Tap a network to change its password; the trash symbol
removes it.

To add your home WiFi, search for networks under *Known Networks*. The module's WiFi pauses for a few
seconds during the search.

| Setting | Default | What it does |
| --- | --- | --- |
| *WiFi mode* ↻ | *Access point* | offer a network, join one (*Client*), both, or off |
| *Access point* ↻ | `OVMS` | the network the module offers |
| *Client network* ↻ | any known one | join only this network |
| *Prefer cellular while the vehicle is on* | off | uses the modem instead of WiFi while driving |
| *Online only with a server connection* (original) | *Automatic* | reconnects if the server cannot be reached for two minutes |
| *Good* / *Bad signal level* | −87 / −89 dBm | below this the module looks for a better network |
| *Reconnect immediately on bad signal* | off | |
| *Restart without an IP address* | off | restarts the module after five minutes without an address |
| *Access point + client timeout* | off | switches the module's own network off when nobody uses it |

Changing the mode over the direct connection can disconnect you.

## Cellular

Only for modules with a modem.

| Setting | Default | What it does |
| --- | --- | --- |
| *SIM PIN* ↻ | – | only if your card has one |
| *Data connection* ↻ | on | off: the modem is used for SMS and GPS only |
| *APN*, user name, password ↻ | – | from your mobile provider |
| *Network type* | *Automatic* | |
| *GPS* | off | **needed for the map and for trips** |
| *DNS servers* | from the network | up to three addresses |
| *IP version* ↻, *Prefer IPv6* (fork) | both, on | |
| *Modem driver* ↻ (original), *Modem baud rate* ↻ (fork) | *Automatic*, 115200 | |
| *Good* / *Bad signal level* | −93 / −95 dBm | below this the module prefers WiFi |
| *Set clock from GPS* ↻ | off | |
| Clock and time zone from the cellular network (original) | off | |
| *SMS commands* | off | |

**GPS While Parked** saves the 12 V battery: the module can pause GPS after parking (*Pause after
parking*), check the position now and then (*Check again every*, *GPS on for*), and do so less often
when the car stands for days (*Long parking after*, normally 3 days, five times less often).

**Firewall** (fork): blocks connections from outside; you can open up to eight ports.

## Time & Time Zone

Shows the module's clock and lets you choose the time zone by region. The climate scheduler, for
example, follows this clock.

## Autostart

What the module starts when it boots. Nearly all entries apply after a restart.

| Setting | Default | What it does |
| --- | --- | --- |
| *Auto init level* | full | with *Off* the module can only be reached over USB |
| WiFi mode and networks | as under [WiFi](#wifi) | |
| *Start modem* | off | needed to go online with a SIM card |
| *GPS*, *Set clock from GPS* | off | |
| *Vehicle type* | – | your car model |
| *Start server V3 (MQTT)* | off | needed for a PyOVMS server or MQTT broker |
| *Start server V2* | off | needed for a V2 server |
| *JavaScript engine* | on | for plugins and scripts |
| *Autoload DBC files* | off | from the SD card |
| *Power on external 12 V*, *Start OBD2 ECU* | off | for connected accessories |

## Vehicle

| Setting | Default | What it does |
| --- | --- | --- |
| *Vehicle type* | – | your car model, applies at once |
| *Vehicle ID* ↻ | – | the app must be changed to the new ID as well |
| *Vehicle name* | – | optional |
| *PIN* | – | for locking, unlocking and valet mode |
| *Calibration factor* | 195.7 | corrects the 12 V measurement |
| *Reference voltage* | 12.6 V | full 12 V battery at rest |
| *Alert threshold* | 1.6 V | alert when the voltage is this far below the reference |
| *Shutdown voltage*, *Shutdown delay* | –, 2 min | the module goes to deep sleep below this voltage |
| *Wakeup voltage*, *Wakeup test interval* | –, 60 s | when it starts again |
| *Module Units* | metric, Celsius, kPa | for the module's own displays and a V2 server |

**Automatic power management** (off) protects the 12 V battery of a parked car: WiFi off after
24 hours, modem off after 96 hours. The original firmware can also switch the modem off while on WiFi;
the fork shuts down 30 minutes after a 12 V alert.

**Periodic power saving** (original, off) is for cars that stand for a long time: after 4 days the
module switches off and only wakes up every 6 hours for 15 minutes.

For some car models (`SQ`, `TGTC`) you can also assign the tire pressure sensors to the wheels.

## Server connection

The connection to a PyOVMS server or MQTT broker. The status is at the top.

**How often the module sends data** — more often means fresher values but more data and power use:

| When | Default |
| --- | --- |
| *App connected* | every 10 s (fork: 3 s) |
| *Vehicle on* | every 5 s |
| *Charging* | every 10 s |
| *Awake* | every 60 s |
| *Idle* | every 600 s |
| *Send everything* | every 1200 s |

*Send changes immediately* is off by default, as it uses more mobile data.

**Connection** holds server, port, TLS, user name and topic prefix. The setup wizard writes these
values; a change can disconnect the module from your app.

**Advanced** options, such as *Keepalive* (1740 s, fork 120 s), *Client ID* (must be unique for each
module), queue sizes and the waiting times between attempts, normally stay as they are. *Limit
retain to 8 topic levels* is meant for AWS IoT Core.

## V2 server

The same for the connection to an OVMS V2 server: address, port, TLS, password and how often data is
sent (60 s with the app connected, otherwise 600 s).

- *Paranoid mode* encrypts the data end to end. This app cannot read such data, so leave it off.
- *Replace commas* and *Tyre fix for the old iOS app* are for older apps.

If the app itself uses the V2 server, a change here can disconnect it.

## Notifications & Logging

| Setting | Default | What it does |
| --- | --- | --- |
| *Minimum charge* | 0 % (off) | alert when the state of charge falls below this |
| *Moved while parked* | 500 m | theft alert when the parked car moves this far |
| *Repeat theft alert* | 15 min | 0 = only once |
| *Valet range* | 0 m (off) | alert when the car goes further than this in valet mode |
| *Repeat valet alert* | 15 min | 0 = only once |
| *Trip report* | off | a message after each trip |
| *Minimum trip length* | 0.2 km | for the trip report |
| *Keep trip log for*, *Keep grid log for* | 0 days (off) | records on the server, see [Data Logs](#data-logs) |
| *Location streaming* | 0 s | 0 = as often as the server connection sends |
| *Task logging*, *Heap integrity alert* | off | for troubleshooting |

## Pushover

Lets the module send messages directly through [Pushover](https://pushover.net). Enter your *User key*
and *Application token*, switch on *Send Pushover messages* and check it with *Send test message*.

Under *Notifications* and *Events* you choose which messages are sent, and with which priority. Types
without an entry are not sent. Emergency messages repeat every 30 s for up to 1800 s until you
confirm them.

## System Log

Lets the module write a log, for example to an SD card, when you are looking for a fault.

| Setting | Default |
| --- | --- |
| *Log to file* | off |
| *File path* | must start with `/sd` or `/store` |
| *Maximum file size* | 1024 kB, then a new file starts |
| *Keep archives for* | 30 days; 0 = forever |
| *Default level*, *Component Levels* | how much detail is logged |

*Log Files* lists the files. *View* and *Download* need the
[direct connection](dashboard.md#direct-connection-module-wifi), deleting works everywhere. Use *Close
log file* before you take out the SD card.

## Live Log

Shows what the module logs right now, only over the direct connection. You can pause, filter and save
it. Scroll up to hold the view; the chip with the number of new lines takes you back to the end.

## Locations

Places the module recognizes, for example your home. When the car arrives or leaves, the module can
send a message or press a Homelink button. Not available through a V2 server.

*Add location* asks for:

| Field | |
| --- | --- |
| *Name* | one word; cannot be changed later |
| Position | type it in, or *Use the vehicle's position* |
| *Radius* | in meters |
| *Actions* | *On entering* or *On leaving*: *Send a message* or *Press a Homelink button* |

## Web Server

Options for the module's own web interface. *File access* must be on to view log files in the app. Keep
*Protect all files* and *Require login* (fork) on, so that nobody else in the same network can read your
files.

## Module Password

The password for the web interface, the module's console and the direct connection. Enter a new one with
at least 8 characters. For each network the module offers you can choose whether it gets the same
password. The app remembers the new password for you.

If you are connected through that network, the change disconnects you. The module never shows its
current password.

## Diagnostics

| Card | Content |
| --- | --- |
| *Boot & Crashes* | uptime, restarts and crashes. *Restart module* takes it offline for about a minute |
| *Module* | summary |
| *Networking*, *Cellular* | connection status |
| *SD Card* | status, *Mount* and *Unmount* |

## Firmware Update

Keeps the module up to date. Open *Module Configuration* → *Firmware Update*.

1. *Check for updates* shows the installed and the available version, with *Release notes*.
2. *Install update* lets the module download the new version (4–7 MB) and restart. Do not
   unplug the module while this runs.
3. You may leave the page: *Stop watching* only ends the display, not the update.

If the module is online over its SIM card only, first switch on *Allow via cellular*.

| Setting | Default | What it does |
| --- | --- | --- |
| *Automatic updates* | on | checks at night and installs by itself |
| *Update time* | 2 o'clock | in the module's time |
| *Version tag* | that of the running version | `main` for releases, `edge` for development versions; the original also has `eap` |
| *Update server* | depends on the firmware | |

**If an update causes trouble:** *Firmware Images* lists the versions stored in the module. Tap the
previous one to use it at the next restart. If the firmware supports it, the module also goes back by itself after three
crashes (*Fallback After an Update*).

**From a file:** *Choose file & flash* installs a firmware file from the phone. It needs the direct
connection and firmware later than 3.3.006.

## Configuration Parameters

Every setting of the module, for experts. The search finds names, values and descriptions. Tap a
parameter to see its entries; the pen changes a value, *Delete Item* restores the default. Passwords are
not shown.

Through a V2 server only a fixed selection is available: vehicle, modem, network, connection and the
numbered vehicle features. The [V2 protocol](../technical/v2-protocol.md#module-configuration) page
lists them.

## PyOVMS Configuration

What the server does for the active vehicle. Open *Config* → *PyOVMS Configuration*; only with a
PyOVMS server.

| Setting | What it does |
| --- | --- |
| *Trip tracking* | records your [trips](trips-and-charging.md#vehicle-trips) |
| *Charge logging* | records your [charges](trips-and-charging.md#charge-logs) |
| *History* | records values for the [charts](trips-and-charging.md#history), if the server offers it |
| *Notification source* | which connection messages are taken from, if the car uses both V3 and V2 |

**Notification targets** lists the phones, ntfy topics and email addresses that receive messages:

- *Add ntfy topic* takes the topic and, if you do not use ntfy.sh, your server.
- *Add email recipient* sends a confirmation link. Until it is opened, the address is marked as
  unconfirmed; you can send the link again.
- *This device* marks your phone. If you remove it, push messages stop here until the app connects
  again.

## Data Logs

Records the module uploaded to the server, by type. Open *PyOVMS Configuration* → *Data Logs*. If the
list is empty, set *Keep trip log for* or *Keep grid log for* under
[Notifications & Logging](#notifications--logging).

## Crash & Debug Logs

Crash reports and debug data of the module, for the developers of the firmware. *Copy* puts a report on
the clipboard. Open *PyOVMS Configuration* → *Crash & Debug Logs*.

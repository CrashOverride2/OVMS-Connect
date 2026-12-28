# OVMS V2 protocol (TCP)

The original OVMS protocol as the app's third connection, next to MQTT and the direct link to the module. This page
describes what [lib/core/services/v2/](../../lib/core/services/v2/) implements. For users, the most useful part is
[What does not work over V2](#what-does-not-work-over-v2).

## Overview

- V2 has no topics and no metrics that can be requested individually. The module sends a few fixed record types whose
  meaning depends on the field position.
- A connection belongs to exactly one vehicle. The app signs in with the vehicle ID and the *Vehicle server password*,
  not with an account.
- The module sends about every 60 seconds while an app is connected (`server.v2 updatetime.connected`), otherwise every
  600 seconds (`updatetime.idle`).
- Data arrives only while the app is open. In the background the connection is closed after 10 seconds and opened again
  on return.

The app translates each record into metric topics (`v/b/soc` and so on) and hands them to the normal receive path.
Everything behind it – screens, cache, console – does not distinguish the connections.

| File | Purpose |
| --- | --- |
| [ovms_v2_crypto.dart](../../lib/core/services/v2/ovms_v2_crypto.dart) | HMAC-MD5, RC4, handshake token |
| [ovms_v2_connection.dart](../../lib/core/services/v2/ovms_v2_connection.dart) | socket, sign-in, lines, keepalive, reconnecting |
| [ovms_v2_codec.dart](../../lib/core/services/v2/ovms_v2_codec.dart) | record → metrics |
| [ovms_v2_command_queue.dart](../../lib/core/services/v2/ovms_v2_command_queue.dart) | command numbers, queue, responses |
| [ovms_v2_config_channel.dart](../../lib/core/services/v2/ovms_v2_config_channel.dart) | parameters and features (commands 1–4) |

## Setup and credentials

*Other server* → *OVMS V2 Server (TCP)* asks for host, port, TLS, *Vehicle ID* and *Vehicle server password*. Saving
creates the vehicle, makes it active and connects.

| Setting | Stored in |
| --- | --- |
| Host, port, TLS, certificate exemption | the app's server settings (`mqtt_server`, `mqtt_port`, `mqtt_use_tls`, `mqtt_ignore_ssl_errors`), plus `server_type` = `v2` |
| Server password | secure storage, per vehicle |
| A vehicle's own server | `v2Host`, `v2Port`, `v2UseTls` of the vehicle; empty = configured server |

If a vehicle has its own host but no port, the default port for its TLS setting applies. The certificate exemption
covers such a host only if it is the host it was granted for. If the password is missing, the connection shows an error
instead of "connecting".

## Connection

| | Port |
| --- | --- |
| without TLS | 6867 |
| with TLS | 6870 |

### Sign-in

```
App    → MP-A 0 <clientToken> <base64(HMAC-MD5(password, clientToken))> <VEHICLE-ID>
Server → MP-S 0 <serverToken> <base64(HMAC-MD5(password, serverToken))>

Session key = HMAC-MD5(password, serverToken + clientToken)   (16 raw bytes)
```

- Tokens are 22 characters from the Base64 alphabet. They are sent as text and not decoded.
- The server token comes first in the session key. If swapped, the sign-in succeeds, but every line after it is
  unreadable.
- The `0` is the protection scheme (HMAC-MD5 and RC4). Module and server know no other; if the server answers with
  another value, the app stops without a further attempt.
- The vehicle ID is sent in upper case.
- The app checks the server's digest. If it does not match the password, the app stops without a further attempt.

### Encrypted lines

After signing in, every line is `base64(RC4("MP-0 " + code + payload))`, ended with `\r\n`.

- There is one RC4 stream per direction, which runs for the whole connection. Both sides discard the first 1024 bytes.
- A line that cannot be decrypted means that the streams are out of step. The app then reconnects. Invalid UTF-8 after
  decryption is not such a case; the record is kept.
- More than 64 KiB without a line end counts as the wrong kind of peer, and the connection is closed.
- The keepalive is an empty line every 60 seconds. It does not change the RC4 stream. PyOVMS disconnects an idle app
  after 1200 seconds.

### Rejection and reconnecting

The server answers a wrong vehicle ID and a wrong password in the same way: it closes the connection without a message.
The app cannot tell them apart and names both causes in the error message.

| Case | Behavior |
| --- | --- |
| Connection closed during sign-in | next attempt after 20 s at the earliest; after 3 rejections in a row, stop with an error |
| Host unreachable | normal retries with growing intervals, without a limit |
| Socket open but no answer for 15 s | counts as a network error and is retried |
| Connection lost after sign-in | normal retries |

There is a reason for the limit of 3 attempts: PyOVMS blocks an address for 60 minutes after 10 failed V2 sign-ins
within 60 seconds.

## Records

| Code | Content | Used in the app for |
| --- | --- | --- |
| `S` | status and charging | metrics |
| `D` | doors and environment | metrics |
| `L` | position | metrics |
| `F` | firmware and vehicle data | metrics |
| `Y` | tires | metrics |
| `X` | generator / V2G | metrics |
| `Z` | vehicle connected to the server (1/0) | status *Vehicle Offline* |
| `T` | age of the stored data in seconds | data age in the status line |
| `P` | notification: `PI` info, `PE` error, `PA` alert | notification list |
| `c` | response to a command | console, module pages |
| `E` | paranoid mode | notice, see below |
| `W` | older form of the tire data | discarded, always follows `Y` |

Other codes are ignored, as are additional fields at the end of a record. An empty field means "unknown" and is not
written as a metric.

Whether `P` arrives depends on the server: PyOVMS does not forward these records to apps but sends them through its own
notification channels.

### Data age

The server stores the last record of each type and replays it at every sign-in, even if the vehicle has not been
connected for weeks. The time of arrival therefore says nothing about the age.

- `T` determines when the values are from. Records arriving later set the time to "now", unless the server has reported
  with `Z` = 0 that the vehicle is not connected.
- Up to 3 minutes the data counts as current. After that the status line shows stale data or, with `Z` = 0, that the
  vehicle is offline.
- From one minute on, the age stands in brackets behind the status.

V2 does not transfer the module's clock, so `m/time/utc` is missing.

### Units

Field 2 of the `S` record is `K` (kilometers) or `M` (miles). Eleven fields follow this setting, marked **E** in the
tables. The app converts them to kilometers and km/h on receipt, so that all connections deliver the same units.

In the firmware only the V2 server evaluates `units.distance`: `ovms_server_v2.cpp` passes `m_units_distance` when
building these fields. The V3 server (`OvmsServerV3::TransmitMetric` in `ovms_server_v3.cpp`) sends `metric->AsString()`
without a unit, that is, always the metric's metric unit.

- Over V2 the module also decides how distances are *displayed*. In the meantime a notice replaces the app's setting;
  the user's own choice stays stored and applies again as soon as V2 is left.
- Temperatures always arrive in °C, regardless of `vehicle units.temp`. The temperature unit remains a setting of the
  app.

## Field mapping

Field numbers start at 1. **E** = follows `K`/`M`, **÷10** = tenths, **0/1** = passed on as `yes`/`no`, **−1** = "not
set" and discarded. Fields not listed are not used.

### `S` – status and charging

| Field | Metric | | Field | Metric | |
| --- | --- | --- | --- | --- | --- |
| 1 | `v/b/soc` | | 23 | `v/c/limit/soc` | |
| 2 | – | `K`/`M` | 28 | `v/c/duration/range` | |
| 3 | `v/c/voltage` | | 29 | `v/c/duration/soc` | |
| 4 | `v/c/current` | | 30 | `v/b/range/full` | E |
| 5 | `v/c/state` | text | 33 | `v/b/voltage` | |
| 6 | `v/c/mode` | text | 34 | `v/b/soh` | |
| 7 | `v/b/range/ideal` | E | 35 | `v/c/power` | |
| 8 | `v/b/range/est` | E | 36 | `v/c/efficiency` | |
| 9 | `v/c/climit` | | 37 | `v/b/current` | |
| 10 | `v/c/time` | seconds | 38 | `v/b/range/speed` | E |
| 12 | `v/c/kwh` | ÷10 | 39 | `v/c/kwh/grid` | |
| 13 | `v/c/substate` | number → text | 40 | `v/c/kwh/grid/total` | |
| 16 | `v/c/timermode` | 0/1 | 41 | `v/b/capacity` | |
| 17 | `v/c/timerstart` | | 42 | `v/c/timestamp` | −1 |
| 19 | `v/b/cac` | | | | |
| 20 | `v/c/duration/full` | | | | |
| 22 | `v/c/limit/range` | E | | | |

Values of field 13: 1 `scheduledstop`, 2 `scheduledstart`, 3 `onrequest`, 5 `timerwait`, 7 `powerwait`, 13 `stopped`, 14 `interrupted`.

### `D` – doors and environment

| Field | Metric | |
| --- | --- | --- |
| 1 | bit field doors 1 | see below |
| 2 | bit field doors 2 | |
| 3 | `v/e/locked` | 4 = locked, 5 = unlocked |
| 4 | `v/i/temp` | |
| 5 | `v/m/temp` | |
| 6 | `v/b/temp` | |
| 7 | `v/p/trip` | E, ÷10 |
| 8 | `v/p/odometer` | E, ÷10 |
| 10 | `v/e/parktime` | |
| 11 | `v/e/temp` | |
| 12 | bit field doors 3 | |
| 15 | `v/b/12v/voltage` | |
| 16 | bit field doors 4 | |
| 17 | `v/b/12v/voltage/ref` | |
| 18 | bit field doors 5 | |
| 19 | `v/c/temp` | |
| 20 | `v/b/12v/current` | |
| 21 | `v/e/cabintemp` | |

| Bit field | Bits |
| --- | --- |
| Doors 1 | `0x01` `v/d/fl`, `0x02` `v/d/fr`, `0x04` `v/d/cp`, `0x08` `v/c/pilot`, `0x10` `v/c/charging`, `0x40` `v/e/handbrake`, `0x80` `v/e/on` |
| Doors 2 | `0x08` `v/e/locked`, `0x10` `v/e/valet`, `0x20` `v/e/headlights`, `0x40` `v/d/hood`, `0x80` `v/d/trunk` |
| Doors 3 | `0x01` `v/e/awake`, `0x02` `v/e/cooling` |
| Doors 4 | `0x02` `v/e/alarm` |
| Doors 5 | `0x01` `v/d/rl`, `0x02` `v/d/rr`, `0x10` `v/e/charging12v`, `0x20` `v/e/aux12v`, `0x80` `v/e/hvac` |

Field 9 (speed) is not used: it is always km/h, while `L` field 7 follows the configured unit. Using both would give different values depending on which record came last.

### `L` – position

| Field | Metric | | Field | Metric | |
| --- | --- | --- | --- | --- | --- |
| 1 | `v/p/latitude` | | 12 | `v/b/energy/recd` | kWh |
| 2 | `v/p/longitude` | | 13 | `v/i/power` | |
| 3 | `v/p/direction` | | 14 | `v/i/efficiency` | |
| 4 | `v/p/altitude` | | 15 | `v/p/gpsmode` | |
| 5 | `v/p/gpslock` | 0/1 | 16 | `v/p/satcount` | |
| 7 | `v/p/speed` | E | 17 | `v/p/gpshdop` | |
| 8 | `v/p/trip` | E, ÷10 | 18 | `v/p/gpsspeed` | E |
| 10 | `v/b/power` | | 19 | `v/p/gpssq` | |
| 11 | `v/b/energy/used` | kWh | | | |

### `F` – firmware and vehicle data

| Field | Metric | |
| --- | --- | --- |
| 1 | `m/version` | |
| 2 | `v/vin` | |
| 3 | `m/net/sq` | scale 0…31, converted to dBm with `−113 + 2 × value`, 0 = unknown |
| 5 | `v/type` | |
| 6 | `m/net/provider` | |
| 7 | `v/e/serv/range` | always km, −1 |
| 8 | `v/e/serv/time` | −1 |
| 9 | `m/hardware` | |
| 10 | `m/net/mdm/mode` | |

### `Y` – tires

The record describes itself: first the number and names of the wheels, then four sections of the form `count,values…,validity`. Validity −1 = not present, 0 = stale, 1 = valid. Single values may be empty.

| Section | Metric |
| --- | --- |
| 1 | `v/t/pressure` |
| 2 | `v/t/temp` |
| 3 | `v/t/health` |
| 4 | `v/t/alert` |

### `X` – generator / V2G

| Field | Metric | | Field | Metric | |
| --- | --- | --- | --- | --- | --- |
| 1 | `v/g/generating` | 0/1 | 13 | `v/g/limit/soc` | |
| 2 | `v/g/pilot` | 0/1 | 14 | `v/g/kwh` | |
| 3 | `v/g/voltage` | | 15 | `v/g/kwh/grid` | |
| 4 | `v/g/current` | | 16 | `v/g/kwh/grid/total` | |
| 5 | `v/g/power` | | 17 | `v/g/time` | |
| 6 | `v/g/efficiency` | | 18 | `v/g/timermode` | 0/1 |
| 7 | `v/g/type` | | 19 | `v/g/timerstart` | |
| 8 | `v/g/state` | | 20 | `v/g/duration/empty` | |
| 9 | `v/g/substate` | | 21 | `v/g/duration/range` | |
| 10 | `v/g/mode` | | 22 | `v/g/duration/soc` | |
| 11 | `v/g/climit` | | 23 | `v/g/temp` | |
| 12 | `v/g/limit/range` | E | 24 | `v/g/timestamp` | −1 |

## Commands

```
App    → C<number>[,arguments]
Server → c<number>,<result>[,data]
```

Result: 0 = OK, 1 = failed, 2 = unsupported, 3 = unimplemented.

The app works with shell text everywhere. It converts standard actions into the matching number; everything else goes to
the module's shell as command 7.

| Input | Sent |
| --- | --- |
| `lock <PIN>` | `20,<PIN>` |
| `unlock <PIN>` | `22,<PIN>` |
| `valet <PIN>`, `valet on <PIN>` | `21,<PIN>` |
| `unvalet <PIN>`, `valet off <PIN>` | `23,<PIN>` |
| `charge start` / `charge stop` | `11` / `12` |
| `charge mode standard`, `storage`, `range`, `performance` | `10,0`, `10,1`, `10,3`, `10,4` |
| `charge current <A>` | `15,<A>` |
| `wakeup` | `18` |
| `homelink 1` … `3` | `24,0` … `24,2` |
| `charge cooldown`, `cooldown` | `25` |
| `climatecontrol on` / `off` | `26,1` / `26,0` |
| anything else | `7,<text>` |

- Locking and valet without a PIN are not converted, because the module refuses such a command.
- Homelink counts from 1 in the shell and from 0 in the command.
- An unknown charge mode goes to the shell; as a number, the module would read it as 0 (standard).

### Queue

A response can only be assigned by the command number, and the server discards a second command with the same number
without a message. The app therefore sends only one command per number at a time.

| Limit | Value |
| --- | --- |
| Waiting for a response | at least 30 s from sending (the server gives up after 20 s) |
| Waiting for a free number | at most 60 s; after that the command is not sent and reported as not sent |

Responses go to all connected apps. A response without a matching command is ignored. Commands 1 and 3 answer with 32
lines `<index>,<count>,<value>`, which the app collects; if the series breaks off, it delivers what has arrived once the
waiting time is over.

## Module configuration

Instead of the full editor, *Configuration Parameters* opens a fixed selection over V2
([v2_config_screen.dart](../../lib/presentation/screens/v2_config_screen.dart)). The firmware determines which settings
exist.

| Slot | Setting | Group | Note |
| --- | --- | --- | --- |
| 0 | `vehicle registered.phone` | *Vehicle* | |
| 1 | `password module` | *Connection and passwords* | password |
| 2 | `vehicle units.distance` | *Vehicle* | takes effect only after a restart of the V2 server in the module |
| 4 | `server.v2 server` | *Connection and passwords* | disconnects |
| 5 | `modem apn` | *Modem* | |
| 6 | `modem apn.user` | *Modem* | |
| 7 | `modem apn.password` | *Modem* | password |
| 8 | `vehicle id` | *Connection and passwords* | disconnects |
| 9 | `password server.v2` | *Connection and passwords* | password, disconnects; the app takes over the new value |
| 14 | `auto vehicle.type` | *Vehicle* | |
| 22 | `network dns` | *Network* | |
| 23 | `vehicle timezone` | *Vehicle* | |

The other 12 of the 24 slots are unused in the firmware. The screen shows passwords masked and never puts them into an
input field; an empty password is not saved.

*Vehicle features* holds 32 numbered slots (commands 1 and 2). Four of them come from the firmware's base class
`OvmsVehicle`, and only these are named by the app: 8 `vehicle/stream`, 9 `vehicle/minsoc`, 14 `vehicle/carbits` and 15
`canwrite`. All others are defined by each vehicle module itself, so there is no general table:

| Vehicle | Own slots |
| --- | --- |
| Renault Twizy | 0, 1, 2, 6, 7, 10–13, 16 |
| Renault Zoe | 10, 11 |
| smart EQ | 1–7, 10–13 |

Many vehicle modules keep slot 15 in a parameter of their own, such as `xrz/canwrite` for the Zoe; the app shows the
matching name based on the vehicle type. For the Twizy it is a bit field for five settings (`canwrite`, `autoreset`,
`kickdown`, `autopower`, `console`), and the app opens a dialog with one switch per setting.

An unsupported slot reads as 0. Only writing shows the difference: the module refuses with a message of its own, which
the screen displays.

## What does not work over V2

| Function | Reason | What the app does |
| --- | --- | --- |
| *Trips*, *Charge Logs*, *Timeline*, *History* | need a PyOVMS server | entries hidden |
| Push notifications | registration only through PyOVMS | not available, notice in the settings |
| Server backups of the app configuration | PyOVMS only | only file export and import |
| Full configuration editor, *Locations* | shell responses can lose commas, see below | editor replaced by the fixed selection, *Locations* hidden |
| Text fields on the module pages, Pushover events | same reason | read-only |
| *Climate Scheduler* | same reason | hidden |
| Refreshing values | the protocol has no way to request them | refresh gesture and button are missing |
| Finding vehicles | a connection knows only one vehicle | vehicles are added one by one with ID and password |
| Setup wizard for modules | sets up server V3 | not offered |
| Widgets for other vehicles | one connection = one vehicle | nothing is received for inactive vehicles |
| Cell and pack statistics, vehicle-specific metrics (`x…`) | not in the data stream | displays do not appear, because the metric is missing |

The direct link over the module's WiFi transfers without loss. While it is active, the full editor and *Locations* are
available even with a V2 server configured.

## Peculiarities of the firmware

**Commas in shell responses.** Responses to command 7 and the text fields in `F` pass through `mp_encode` in the module.
It turns line breaks into `\r`, which the app reverses. Firmware up to 3.3.006 also replaces every `,` with `;`, newer
firmware only with `[server.v2] workaround.legacy_field_enc`. This cannot be reversed, and the app cannot tell which case
applies. An editor writing back a value read this way damages it. Measured on a module:

| Way | `vehicle timezone` |
| --- | --- |
| serial console | `CET-1CEST,M3.5.0,M10.5.0/3` |
| command 3 | `CET-1CEST,M3.5.0,M10.5.0/3` |
| command 7 | `CET-1CEST;M3.5.0;M10.5.0/3` |

With semicolons the module can no longer evaluate the rule. Commands 3 and 4 do not use `mp_encode` in any firmware
version, so the fixed selection is lossless.

**`units.distance` takes effect late.** The V2 server in the module reads the setting only when it starts. Until
`server v2 stop` / `server v2 start` it sends the old unit, while the shell and web interface change at once. The app
follows the data stream and therefore shows correct values in both states.

**`units.temp` has no effect on V2.** The module converts only for its own shell and keeps sending °C.

**Differences from the firmware's protocol documentation.** The sending code of the module is authoritative:

| Field | Actual |
| --- | --- |
| `S` 10 | charge time in seconds, not minutes |
| `L` 11, 12 | kWh, not Wh |
| Doors 1, bit `0x20` | unused, not always 1 |
| Doors 4, alarm | bit `0x02`, not `0x04` |

**Values not set.** For several fields the module sends 0 if the metric was never set. A temperature of 0 °C can
therefore mean "unknown".

**Paranoid mode.** The module then also encrypts its records with the module password (`EM…`). The app cannot read them
and reports this once as a notification. An `ET…` alone is no proof: the server stores this token and repeats it at every
sign-in, even after the mode was switched off.


# MQTT protocol

How the app talks to an OVMS module over MQTT. Authoritative in the code:
[`topic_generation_mixin.dart`](../../lib/core/providers/mixins/topic_generation_mixin.dart),
[`mqtt_service.dart`](../../lib/core/services/mqtt_service.dart),
[`ovms_command_channel.dart`](../../lib/core/services/ovms_command_channel.dart).

## Topics

All topics start with a prefix:

```
ovms/{username}/{vehicleId}/
```

`{username}` is the MQTT user name. If your prefix differs, enter it for the vehicle as *Custom Topic
Base Path*.

| Topic after the prefix | Direction | Content |
| --- | --- | --- |
| `metric/{name}` | module → app | metric, for example `metric/v/b/soc` |
| `event/{name}` | module → app | event |
| `notify/{type}/…` | module → app | notification |
| `client/{clientId}/active` | app → module | presence: `1` or `0` |
| `client/{clientId}/command/{requestId}` | app → module | shell command |
| `client/{clientId}/response/{requestId}` | module → app | its response |
| `client/{clientId}/request/metric` | app → module | request metrics |

Metric names are written with `/` in topics and with `.` in commands and requests (`v/b/soc` and
`v.b.soc`).

### Subscriptions

For the active vehicle:

- `metric/#`
- `client/{clientId}/response/+`
- `event/#`
- `notify/#`

For every other saved vehicle the app subscribes only to the individual metrics shown by the home screen
widgets.

## Connection

| Property | Value |
| --- | --- |
| Protocol | MQTT 5 |
| Clean start | yes |
| Session expiry | 300 s |
| Keep alive | 30 s |
| QoS, subscriptions | 0 |
| QoS, publishing | 1 |
| Retain when publishing | never |
| Character set | UTF-8 |

### Client ID

Each installation creates a UUID once and keeps it. It is the `{clientId}` in the topics. At the broker the
app signs in with `{clientId}-` and four random hexadecimal digits, so that two instances do not disconnect
each other.

### Reconnecting

- The delay starts at 500 ms, grows by a factor of 1.5 per attempt up to 60 s, and gets a random surcharge
  of up to 25 %.
- If the broker disconnects three times shortly after connecting, the app waits at least 30 s.
- If the system reports no network, it waits at least 20 s.
- The app gives up only if the TLS handshake fails four times in a row, which points to wrong settings.
- It reconnects only in the foreground. A move to the background of less than 10 s does not end the
  connection.

## Presence

The app reports to the module with `client/{clientId}/active`:

| When | Payload |
| --- | --- |
| After subscribing, then every 30 s in the foreground | `1` |
| Background, disconnecting, changing the vehicle | `0` |
| Connection lost (last will, QoS 1) | `0` |

While a client is active, the module sends at the interval `updatetime.connected`, otherwise at
`updatetime.idle`. Without a new report it drops the client after 120 s.

## Requesting metrics

The setting *Metric Refresh Method* decides which way the app uses.

| Method | What happens |
| --- | --- |
| *By Request Topic (Modern)* | metric name, pattern (`v.*`) or `*` as the payload to `client/{clientId}/request/metric` |
| *Legacy (Server Command)* | command `server v3 update all` or `server v3 update modified` |

According to the app, the request topic needs firmware 3.3.006 or later.

## Commands and responses

1. The app creates a `requestId` (UUID).
2. It sends the command as text to `client/{clientId}/command/{requestId}`.
3. The module runs it in its shell.
4. It answers on `client/{clientId}/response/{requestId}` with the text output.
5. The app assigns the response by the `requestId`.

Example:

```
→ ovms/{username}/{vehicleId}/client/{clientId}/command/{requestId}
  stat

← ovms/{username}/{vehicleId}/client/{clientId}/response/{requestId}
  Not charging
  SOC: 68.0%
```

| Case | What the app does |
| --- | --- |
| No response | after 15 s the command counts as unanswered; slow commands get a longer window |
| Response after the window or with an unknown `requestId` | discarded |
| Empty response | command ran without output |
| Text starts with `Error` | the module refused the command |
| `Error: … too many commands running` | the module runs two commands at a time. Module pages repeat the command within the window, with growing pauses |
| Command with control characters | not sent |
| No connection | not sent |

For requesting metrics and finding vehicles the app uses the fixed IDs `trigger_refresh_all` and
`trigger_refresh_modified`.

## Notifications and events

- The first part after `notify/` is the type, the payload is the text.
- `notify/data/…` and `notify/stream/…` are raw data for the server; the app ignores them.
- If the same message also arrives as a push, it is in the history only once.
- Events appear in the *Event Log*. The same event within 750 ms counts once.

## Retained messages

When subscribing, the broker delivers the values it has stored. The app shows them but does not take them
as a sign of life from the module. Only a message without the retain flag counts as current.

## Finding vehicles

The app subscribes to `ovms/{username}/+/metric/m/version` for 7 s and suggests every vehicle a message
arrives from.

## Changing the vehicle

The change uses the existing connection: the app signs off from the old vehicle with `active` = `0`,
exchanges the subscriptions and reports to the new one.

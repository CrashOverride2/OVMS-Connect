# Overview, vehicle and commands

The screens you use every day. All screens: [overview](README.md).

## Tabs and connection line

<p>
  <img src="../images/overview.webp" width="230" alt="Overview tab of a parked car">
  <img src="../images/overview-charging.webp" width="230" alt="Overview tab while charging">
</p>

At the start the app connects by itself and opens the *Overview* tab. After an update it shows
once what is new. On the first start it offers a short tour (*Start tour* / *No, thanks*).

**On a phone**

| Element | What it does |
| --- | --- |
| Bell | opens the [notifications](#notifications); the number counts the unread ones |
| Vehicle name | swipe it to change to your next or previous vehicle. The dots below show how many there are |
| Button on the right | *Edit Layout* on the *Vehicle* tab |
| Content | swipe left or right to change the tab (not on the map) |

**On a tablet** the tabs are in a rail on the left, which you can hide with *Collapse menu*.
*More* and *Config* show the list and the chosen screen side by side. You change the vehicle with
*Switch Active Vehicle*.

**The connection line** tells you how fresh the data is:

| Shown | Meaning |
| --- | --- |
| Bars | the module's cellular signal, and GPS once it has a fix |
| *CAN* | the car's electronics are awake |
| Voltage | 12 V battery: blue while charging, red below 12.0 V, otherwise green |
| *Connected*, *Direct* | connected through the server, or directly to the module |
| *Connecting...*, *Reconnecting...* | the app is trying; you do not have to do anything |
| *Disconnected*, *Offline* | no connection; *Reconnect* tries again after you disconnected yourself |
| *Connection Error* | tap it to see *Technical details* |
| *Stale Data*, *Vehicle Offline*, *Module Status?* | the app is connected, but the car has not reported for a while |
| *Time Sync Issue* | the clocks of module and phone differ; check the module's [time](module.md#time--time-zone) |

With a V2 server, the age of the data stands in brackets behind the status.

## Direct Connection (Module WiFi)

Near the car you can connect straight to the module, without a server or the internet.

1. Tap the WiFi symbol in the connection line. It appears once the vehicle has the data for a
   direct connection; the setup wizard stores it for you, and you can enter it under
   [Vehicle Management](settings.md#vehicle-management).
2. Tap *Connect*. The app first looks for the module in your home network, then joins the
   module's own WiFi.
3. The status changes to *Direct*. *Cloud* takes you back to the server.

- If another car answers, *Module Identity Check* asks whether to *Connect anyway* or to switch
  to that vehicle.
- If the module's WiFi is off, *Temporarily activate the module hotspot* turns it on through the
  server connection.
- *Module not reachable*: move closer to the car and check the WiFi name and password.

## Overview

The state of your car at a glance, from top to bottom:

| Area | Content |
| --- | --- |
| Picture | your car from the side with the values you placed on it, plus the speed while driving |
| Line below | parked time or drive time, odometer, and the charging time |
| Status card | state of charge, range, battery temperature and power, time to the charge targets |
| Detail card | appears while charging, driving or feeding energy back, with the values that matter then |
| Buttons | up to ten commands or shortcuts of your choice |

You decide which values the cards show, separately for each vehicle, under
[Dashboard Fields](settings.md#dashboard-fields).

**Buttons**

- **Tap** sends the command. Locking, unlocking and valet mode ask for your PIN.
- **Press and hold, then release** to assign another command or to empty the slot.
- **Press and hold, then drag** to move a button.
- Besides commands, a button can open any screen from the *More* tab, or run one of your
  [own commands](#vehicle-commands).

After sending, the app confirms with *'…' command sent.* You only hear from it again if the
module refuses or does not answer. Command buttons are locked without a connection.

Pull down to fetch fresh values (over MQTT).

## Vehicle

<p>
  <img src="../images/vehicle.webp" width="230" alt="Car from above with the lock and temperatures">
  <img src="../images/layout-editor.webp" width="230" alt="Layout editor for the vehicle picture">
</p>

Your car from above: open doors, hood, trunk and charge port, the headlights, tire pressures and
any values you placed yourself. What is shown depends on the car model.

- Zoom with two fingers.
- Tap the pen at the top to arrange values and symbols yourself, see
  [Layout editor](settings.md#layout-editor). Changes are lost if you leave without saving.

## The More tab

A list of all detail screens. The search field *Search metrics…* finds any value by its name and
takes you to it.

| Entry | Shows | Only if |
| --- | --- | --- |
| [Detail screens](vehicle-details.md) | battery, charging, trip, status, network, location and more | |
| *Generator (V2G/V2H)* | feeding energy back | the car supports it |
| [*Vehicle Commands*](#vehicle-commands) | all commands | |
| [*OVMS Console*](#command-terminal) | commands as text | |
| [*Module Configuration*](module.md#module-configuration) | settings of the module | |
| [*Climate Scheduler*](vehicle-details.md#climate-scheduler) | weekly preconditioning | not with a V2 server |
| [*Timeline*, *Trips*, *Charge Logs*, *History*](trips-and-charging.md) | your recordings | PyOVMS server |

## Vehicle Commands

<p>
  <img src="../images/vehicle-commands.webp" width="230" alt="List of vehicle commands">
</p>

Everything you can tell your car to do, under *More* → *Vehicle Commands*. Tap a command to send
it.

| Section | Commands |
| --- | --- |
| *Standard Commands* | lock and unlock (PIN), climate on and off, wake up |
| *Charge Commands* | charge current 6–32 A, charge mode, start, stop, cooldown |
| *Valet / Security* | valet mode on and off (PIN) |
| *Homelink* | buttons 1–3 |
| *Custom Commands* | your own commands |

Which commands work depends on your car model.

- **Change a button's look:** press and hold a command to change its name, icon and color.
- **Your own command:** *Add Custom Command* takes a name, an icon and the text of any OVMS
  command. Switch on *Requires PIN* instead of writing a PIN into the text.
- **Home screen (Android):** *Add to Home Screen* creates a shortcut, see
  [Shortcuts](../shortcuts.md).

## Command Terminal

For advanced users: *More* → *OVMS Console* sends any OVMS command and shows the module's answer.

| Control | What it does |
| --- | --- |
| Arrows | go through your last 20 commands |
| Star | adds the current input to your favorites, or removes it |
| Tap a favorite | sends it at once |
| Press and hold a favorite or a sent line | send it, or copy it into the input field |
| *Reorder favorites* | changes their order |

One command runs at a time. *--- Command timed out ---* means the module did not answer; it may be
asleep or out of coverage.

## Notifications

<p>
  <img src="../images/notifications.webp" width="230" alt="List of notifications">
</p>

The bell opens the last 100 messages of all your vehicles: alerts, errors and information.

- Tap a message to read and copy the full text.
- With several vehicles, the chips at the top show one vehicle at a time.
- *Clear All* deletes the messages, or only those of the chosen vehicle.

A message that arrives while the app is open appears briefly at the bottom; *View* opens the list.
How to receive messages with the app closed is described under
[Notifications](settings.md#notifications) in the settings.

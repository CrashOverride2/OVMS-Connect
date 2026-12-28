# Settings

Everything in the *Config* tab. Changes take effect at once. All screens: [overview](README.md).

<p>
  <img src="../images/config.webp" width="230" alt="Config tab">
</p>

| Group | Pages |
| --- | --- |
| *Connection & Vehicles* | [*Server Connection*](setup.md#server--connection), [*Vehicle Management*](#vehicle-management), [*PyOVMS Configuration*](module.md#pyovms-configuration) |
| *Display* | [*Appearance & Language*](#appearance--language), [*Map & Sources*](#map--sources), [*Dashboard Fields*](#dashboard-fields), [*Unit Preferences*](#unit-preferences) |
| *Behavior & Notifications* | [*Vehicle Data & Behavior*](#vehicle-data--behavior), [*Notifications*](#notifications) |
| *Help & Support* | [*Getting Started*](setup.md#getting-started), [*Automations & Shortcuts*](#automations--shortcuts), [*Developer Options*](#diagnostic-log) |
| *About* | [*What's New*](setup.md#whats-new), *Privacy Policy*, *About OVMS Connect* |
| *Data & Reset* | [*Backup & Restore*](../backup.md), *Reset App* |

- *Search settings* finds pages and single options and takes you right to them.
- *Reset App* deletes all data of the app on this phone and closes it. Backups on the server remain.
- *About OVMS Connect* shows the version, the license and the source code; with a PyOVMS server also
  the server's source code.

## Appearance & Language

<p>
  <img src="../images/appearance.webp" width="230" alt="Color themes and font">
</p>

| Setting | Choices |
| --- | --- |
| *App Color Theme* | *Automatic* follows the phone; or always *Light* or *Dark* |
| Dark design | Cyberpunk (preset), Classic Dark, Oceanic, Sunset, Monochrome, Forest, Nord, Matrix, High Contrast, *Custom* |
| Light design | Daylight (preset), Classic Light, Oceanic Light, Sunset Light, Monochrome Light, Forest Light, Nord Light, High Contrast Light, *Custom* |
| *Font Family* | the phone's own font, Roboto Mono or Droid Sans Mono |
| *Detail Layout* | *Tiles* or *List* for trip and charge details |
| *Language* | English, Deutsch, Español, Français |

**Your own colors:** choose *Custom*, then *Edit Custom Colors*. Light and dark have separate colors.
*Reset to Defaults* discards your colors without asking.

## Map & Sources

| Setting | What it does |
| --- | --- |
| Map provider | *OpenStreetMap (Default)* works without setup. *Protomaps (PMTiles)* uses your own map archive and needs its web address |
| *Map Style* | look of the Protomaps map, also with your own colors |
| *Map Label Font Size* | 50–200 % (Protomaps) |
| *Charge Points on Map* | how many of the last charges to show, 1–100 |
| *Automatic Zoom* | zooms out at higher speed while following the car. You can change the levels; *Reset thresholds* restores them |
| *Map Button Visibility* | hides map tools you do not use |
| *Clear Map Cache* | deletes stored map images, for example if the map looks wrong |

## Dashboard Fields

<p>
  <img src="../images/dashboard-fields.webp" width="230" alt="Editor for the dashboard cards">
</p>

Decides what the *Overview* tab shows. Every vehicle has its own selection.

| Tab | What you change |
| --- | --- |
| *Charging*, *Driving*, *Generator* | the values in the card that appears in that situation, up to ten each |
| *Vehicle Status* | the status card that is always visible |
| *Buttons* | the command buttons |

**Values:** drag to sort. *Add metric* offers ready-made fields and every value of your car, with a
search. *Customize* sets name, unit and icon. The eye shows a preview, *Restore defaults* goes back.

**Status card:** tap an element to select it; press, hold and drag to move it. For each value you
choose size, position and *When to show*: *Parked*, *Driving*, *Charging* or *Generating*. The bar
can show another value than the state of charge.

**Buttons:** tap a slot to assign it; press, hold and drag to move it.

## Unit Preferences

| Setting | Choices |
| --- | --- |
| *Measurement System* | metric or imperial |
| *Temperature Unit* | Celsius or Fahrenheit |
| *Tire Pressure Unit* | bar, psi or kPa |
| *Energy Consumption Unit* | Wh/km or kWh/100 km; per mile with imperial units |

With a V2 server the module decides on kilometers or miles.

Most numbers follow the measurement system, whatever the language: metric shows 7,1 kW and
48.214 km, imperial shows 7.1 kW.

## Vehicle Data & Behavior

| Setting | Preset | What it does |
| --- | --- | --- |
| *Metric Refresh Method* | legacy | how the app asks for fresh values. The modern method needs module firmware 3.3.006 or later |
| *Post-Command Refresh Delay* | 2 s | how long the app waits after a command before it fetches values again; 0 = never |
| *Statistics Bar Timeline* | only periods with data | *Date-correct (with zero gaps)* also shows empty days |
| *Keep Screen On* | off | keeps the phone awake while the app is open. During navigation it always is |
| *Run shortcut links without asking* | off | see [Shortcuts and automations](../shortcuts.md#why-the-app-asks) before you switch this on |

## Notifications

Messages from your car, also when the app is closed.

1. Switch on *Enable Push Notifications* and allow notifications when the phone asks.
2. *Registration Status* should say that this phone is registered. If not, try *Re-register*.

| Your server | Messages while the app is closed |
| --- | --- |
| Turboserv | yes, on Android and iOS |
| another PyOVMS server | on Android with a UnifiedPush app, such as ntfy |
| MQTT broker or V2 server | no |

On Android you can choose the *UnifiedPush Distributor*. Messages by email or ntfy are set up under
[PyOVMS Configuration](module.md#pyovms-configuration). When the car sends a message is decided by
the module, see [Notifications & Logging](module.md#notifications--logging).

## Vehicle Management

<p>
  <img src="../images/vehicle-management.webp" width="230" alt="Saved vehicles">
</p>

The vehicles in the app.

| Do this | To |
| --- | --- |
| Tap a vehicle | make it the active one |
| Press and hold it | change name, model, color and map icon |
| Tap its WiFi symbol | enter the data for the [direct connection](dashboard.md#direct-connection-module-wifi) |
| Tap the trash symbol | remove it from the app; it stays on the server |

**Adding a vehicle**

- **PyOVMS server:** *Vehicles on the Server* opens [your account's vehicles](setup.md#your-vehicles).
- **MQTT broker:** enter the *New Vehicle ID*, or let *Rescan* find your vehicles.
- **V2 server:** enter the ID and the *Vehicle server password*. Each vehicle may be on a server of
  its own.

If an MQTT vehicle uses its own topic, enter it as *Custom Topic Base Path* when editing.

## Layout editor

<p>
  <img src="../images/layout-editor.webp" width="230" alt="Editing the vehicle picture">
</p>

Place values, symbols and tire data on the picture of your car. Open the *Vehicle* tab and tap the
pen, *Edit Layout*. *Top View* and *Side View* are arranged separately; the side view is the picture
on the *Overview* tab.

- Drag an element to move it, tap it to change it.
- Finish with *Save & Exit Edit Mode*.

| Tool | What it does |
| --- | --- |
| *Add* | a value, a symbol that shows a state (for example locked or unlocked), or tire data |
| *Snap to Grid* | helps to align elements |
| *Add Image* | uses your own photo of the car |
| *Export Layout* / *Import Layout* | shares a layout as a file, or loads one. Importing replaces yours after asking |
| *Reset to Predefined Layout* | goes back to the original |

## Automations & Shortcuts

Explains how to run commands from the home screen, Siri, Tasker and similar apps. The full
description is under [Shortcuts and automations](../shortcuts.md).

## Diagnostic Log

If something does not work and you want to report it:

1. Switch on *Developer Mode* under *Config* → *Developer Options*.
2. Open *Diagnostic Log* and repeat what went wrong.
3. Send the log with *Share log file*.

The log contains no passwords, but it does contain your vehicle ID, account name and commands. Share
it only with people you trust.

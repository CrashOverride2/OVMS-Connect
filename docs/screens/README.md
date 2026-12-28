# All screens

What the app offers and where to find it. The names are the ones you see with the app set to
English.

| Page | Content |
| --- | --- |
| [Overview, vehicle and commands](dashboard.md) | the tabs, the dashboard, commands, console, notifications |
| [Map](map.md) | vehicle position, charge points, route to the car |
| [Trips, charging and history](trips-and-charging.md) | trips, charges, timeline, charts |
| [Vehicle details](vehicle-details.md) | battery, charging, tires, network, climate scheduler |
| [Setup and account](setup.md) | first start, sign-in, module wizard, server, backup |
| [Module and server](module.md) | module configuration, firmware, PyOVMS configuration |
| [Settings](settings.md) | appearance, units, vehicles, layout editor, help |

## Finding your way around

The app has five tabs:

| Tab | What you find there |
| --- | --- |
| *Overview* | the most important values and your command buttons |
| *Vehicle* | the car from above: doors, lights, tires, your own values |
| *Map* | where the car is, where you charged, the way to it |
| *More* | all details, trips, charges, commands and the module's configuration |
| *Config* | the app's settings |

<p>
  <img src="../images/more.webp" width="230" alt="More tab: list of all detail screens">
  <img src="../images/config.webp" width="230" alt="Config tab: the app's settings">
</p>

| | Phone | Tablet |
| --- | --- | --- |
| Tabs | bar at the bottom | rail on the left, can be hidden |
| Change tab | tap, or swipe the content (not on the map) | tap |
| Change vehicle | swipe the vehicle's name | *Switch Active Vehicle* |
| *More* and *Config* | an entry opens full screen | list on the left, the entry next to it |
| Notifications | bell at the top | bell at the top |

**Tip:** both *More* and *Config* have a search field at the top. It finds single values and
single settings, not just screens.

## What works with which server

| Function | PyOVMS server | MQTT broker | OVMS V2 server |
| --- | --- | --- | --- |
| Live values and commands | yes | yes | yes, about once a minute while the app is open |
| *Timeline*, *Trips*, *Charge Logs*, *History* | yes | no | no |
| Charge points on the map | yes | no | no |
| Navigation to the vehicle | if the server offers routing | no | no |
| Push notifications | yes, see [Notifications](settings.md#notifications) | only while the app is connected | no |
| *Climate Scheduler* | yes | yes | no |
| Server backups of the app's settings | yes | no | no |
| Module page *Locations* | yes | yes | only over the direct connection |
| *Configuration Parameters* | all | all | a fixed selection; all over the direct connection |
| *PyOVMS Configuration*, logs from the server | yes | no | no |

Independently of the server:

- *Live Log* needs the [direct connection](dashboard.md#direct-connection-module-wifi) to the
  module's WiFi.
- Pulling down to refresh values works over MQTT. Over the other connections values arrive by
  themselves.
- *Generator (V2G/V2H)* appears only for vehicles that can feed energy back.

## Where is …?

| Screen | How to get there |
| --- | --- |
| [*Getting Started*](setup.md#getting-started) | first start, or *Config* |
| [*Server & Connection*](setup.md#server--connection) | *Config* → *Server Connection* |
| [*Your Vehicles*](setup.md#your-vehicles) | after sign-in, or *Vehicle Management* → *Vehicles on the Server* |
| [*Set Up a New Module*](setup.md#set-up-a-new-module) | *Your Vehicles* or *Getting Started* |
| [*Backup & Restore*](setup.md#backup--restore) | *Config* |
| [*What's New*](setup.md#whats-new) | *Config* |
| [*Direct Connection (Module WiFi)*](dashboard.md#direct-connection-module-wifi) | WiFi symbol in the connection line |
| [*Notifications*](dashboard.md#notifications) (list) | bell at the top |
| [*Vehicle Commands*](dashboard.md#vehicle-commands) | *More* |
| [*Command Terminal*](dashboard.md#command-terminal) | *More* → *OVMS Console* |
| [*Vehicle Trips*](trips-and-charging.md#vehicle-trips) | *More* → *Trips*, or the map tools |
| [*Charge Logs*](trips-and-charging.md#charge-logs), [*Timeline*](trips-and-charging.md#timeline), [*History*](trips-and-charging.md#history) | *More* |
| [Battery, charging, status, network, location](vehicle-details.md) | *More* |
| [*Climate Scheduler*](vehicle-details.md#climate-scheduler) | *More* |
| [*Module Configuration*](module.md#module-configuration) and all its pages | *More* |
| [*Firmware Update*](module.md#firmware-update) | *Module Configuration* |
| [*PyOVMS Configuration*](module.md#pyovms-configuration) | *Config* |
| [*Vehicle Management*](settings.md#vehicle-management) | *Config* |
| [Layout editor](settings.md#layout-editor) | *Vehicle* tab → *Edit Layout* |
| [*Appearance & Language*](settings.md#appearance--language), [*Map & Sources*](settings.md#map--sources), [*Dashboard Fields*](settings.md#dashboard-fields), [*Unit Preferences*](settings.md#unit-preferences) | *Config* |
| [*Automations & Shortcuts*](settings.md#automations--shortcuts) | *Config* |
| [*Diagnostic Log*](settings.md#diagnostic-log) | *Config* → *Developer Options* |

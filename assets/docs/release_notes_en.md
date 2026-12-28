## 2.4.3

### New

- PyOVMS configuration: an email recipient now shows when its address has not been confirmed yet. The server first sends a new address a mail with a link and delivers notifications once that is confirmed; you can also have the link sent again there. Requires an OVMS server from 2.8.0.

### Fixed

- Commands: buttons, the voice assistant and shortcuts report success only when the command was really sent. If the module turns a command down or does not answer, for example when locking with a wrong PIN, the app now says so. The PIN also reaches the module with shortcuts for lock, unlock and valet.
- Several vehicles: after switching vehicles, an open module page, the climate schedule or a waiting command could still reach the wrong vehicle. This is fixed.
- Tyre and battery warnings of the highest level were not shown as an alert.
- Connection: more stable after abandoned connection attempts and quick vehicle switches. Without a network the last values stay visible, wrong credentials are reported as such, and a V2 server that does not answer no longer keeps the app on “Connecting” for good.
- Module configuration: a setting counts as saved only once the module confirms exactly that. Accented and special characters arrive unchanged. If the module refuses to be read, defaults are no longer shown instead.
- Firmware update: if the phone loses its network shortly before the end, the update is no longer reported as successful.
- Widgets: “last update” shows the age of the vehicle's data instead of “Just now”. They keep their vehicle and settings when the home screen is restored.
- Small widget: it now adapts to the height of its place on the home screen. In a single grid row, temperature and odometer stay visible instead of being cut off, and with more room the gauge grows.
- Deleted vehicles no longer leave widget data behind, and this device no longer receives push notifications for them.
- Swiping between the tabs: quick and slightly slanted swipes are recognised reliably, also over the vehicle image.
- Layout editor: resetting and importing now ask first.
- History and trips: selected curves survive a loading error, statistics are right across daylight-saving changes, and points without coordinates no longer distort the route.
- Security: the API key stays on your server when a request is redirected, and SIM PINs and keys in map addresses no longer appear in the log.

## 2.4.2

### New

- Swipe between the tabs: on a phone, a swipe to the left or right takes you to the next or previous tab. The map and the zoomed-in vehicle image keep the swipe for themselves – there you switch with the bar at the bottom, as before.

### Fixed

- Module configuration: over the server connection, pages such as “Cellular” sometimes showed every value at its default although the module had stored the changed ones. The module turns a request down while it is handling too many at once; the app now asks again instead of reading the refusal as “nothing stored”.

## 2.4.1

### New

- History: up to four curves can lie over each other, each in its own colour – state of charge and outside temperature, for instance. Curves with different units each get their own scale, the first on the left, the second on the right; tap the chart for the exact values. Your choice is kept and is part of the configuration backup.
- History: besides one day to one year there are now “3 hours” and a period of your own, with a start and end you pick.
- History: the curves are now smooth instead of stair-stepped – a value still holds until a new one arrives, only the transitions are rounded. Pinch with two fingers to zoom into the period and move along it; a button at the top right shows everything again. Turn the phone sideways and the chart fills the whole screen.
- You can now also edit the dashboard buttons under Settings → Dashboard Fields → Buttons – everything about the dashboard in one place. The settings search finds them there. Under Vehicle Commands the button still opens the same editor.
- A more compact header: the title bar and the connection line below it take up less height, leaving more room for the dashboard and the other pages. The connection line now always has the same height, also while connecting.
- Module configuration: a WiFi network can now be open (no password) and get a MAC address of its own. New as well: “Prefer cellular while the vehicle is on” and – with current original firmware – “Online only with a server connection”, the WiFi-related switch-offs of power management and periodic power saving for vehicles left standing for a long time.
- Module configuration: new pages for the V2 server (for the classic OVMS apps), the module's web server, Pushover notifications with a test message, and the module password – when the app changes it, it uses the new one for the direct link right away and, if you like, for the access point too. With current original firmware the clock and time zone can come from the cellular network.
- Configuration editor: descriptions for the smart EQ's 12 V trickle charging and the new V2 server settings.

### Fixed

- Module WiFi settings: a network's side entries (static IP, own MAC) appeared as networks of their own and stayed behind when the network was removed.
- Power management: “Shut down after 12 V alert” is no longer offered on current original firmware, where nothing reads it any more.
- Configuration editor: two Twingo settings the module deletes at boot are no longer offered; the smart EQ's network restart default is now right (20 instead of 30 minutes), and the description of the V2 server's tyre fix for an older app now says what it does.

## 2.4.0

### New

- History: under “More” the app shows the history of your vehicle’s most important values – state of charge, range, battery health, voltages, temperatures, odometer and more – over periods from one day to one year. A gap in the line means the vehicle could not be reached during that time. Requires an OVMS server that records the history; switch it on per vehicle in Settings under “PyOVMS Configuration”.
- Vehicle status card rebuilt (Settings → Dashboard Fields → Vehicle Status): above the charge bar there are three fixed places, under it lines you make yourself – drag a reading onto a place, into a line, or onto the + for a new line. Readings above the bar are as large as the state of charge by default.
- The state of charge is now a reading like any other: move it, resize it, show it only in certain states, or remove it. It brings the card's state icon with it. Your current card keeps it where it was.
- The charge bar can show any metric, with its own minimum and maximum – tap the bar in the editor.

### Fixed

- The dashboard no longer jumps: when a reading on the vehicle status card came or went – the charging loss while charging, for instance – the line wrapped and everything below it moved. Every reading now has a fixed place; one without a value leaves it empty, and a value too long for it is shrunk or shortened instead of wrapped.

## 2.3.11

### New

- Developer options: developer mode records a diagnostic log you can view and share with a bug report.
- Module configuration: set the modem baud rate and the fallback to the previous firmware after a failed update (current firmware).
- Firmware update: when the module refuses an image, the app now tells you why.

### Fixed

- Direct wifi connection: one invalid reading from the module made whole groups of values disappear, such as outside and cabin temperature or the lights.
- The direct wifi connection received no live data when a module password was set.

## 2.3.10

### Fixed

- The vehicle symbol was sometimes missing from the map – on the map tab as well as on the map opened from a charging location, above all for a parked vehicle. It now shows reliably, and so do the charging locations.
- Long entries in selection fields no longer run past the field's edge, for example when switching the wifi mode in the module configuration or when picking a server. A text that is too long is now shortened with “…”.

## 2.3.9

### New

- With more than one vehicle saved, the swipe now works everywhere: the name in the title bar responds on every tab that shows it – vehicle, map and more – not just on the dashboard.
- A tidier title bar: it holds only the bell, the vehicle's name and at most one button of the tab, and the name sits right in the middle on every tab. Switching vehicles is a swipe on the name. Refreshing is a pull on the page, now on the vehicle tab too. The direct WiFi link is the WiFi symbol in the connection line, on every page.
- On the first start the app offers a short tour of its five pages. Decline it, and the other hints stay off too until you turn them back on in the settings.

### Fixed

- Every credential now lives in the device's secure store: the module password, the access point passphrase, vehicle passwords and API keys. A configuration backup no longer carries them along. Command shortcuts are signed as well, so a link runs only the command it was made for, and a vehicle link switches only to a vehicle you have already saved.
- Around the module: if it refuses to restart, the app says so and offers to try again. A refresh no longer overwrites values you have just written. And the wifi settings tell you straight away when a network name or a password is too long.
- The connection to the module holds better: a dropped link is closed cleanly, reconnects are more reliable, and duplicated notifications are gone.
- Smaller fixes: a widget following the selected vehicle shows the right readings right after a switch. A dashboard or layout change that cannot be saved no longer disappears without a word. And if an offline map archive cannot be opened, the standard map appears instead of an empty one.

## 2.3.8

### Fixed

- After switching vehicles, the status line sometimes said “Stale Data” although the selected vehicle was reachable as usual. Live data from another vehicle no longer affects it.
- On some devices the map could not find your own position: after location access was granted, the spinner kept turning. Location tracking and navigation work again.

## 2.3.7

### New

- With more than one vehicle, swipe left or right on the vehicle's name in the dashboard's title bar to switch to the next or the previous one. Dots under the name show which vehicle is selected.

### Fixed

- A tap on a home screen widget opens the app without rebuilding the view – also when the vehicle is already shown. Open tabs keep their state.

## 2.3.6

### New

- A bar shows the progress while a log file is loaded from the module.
- While connecting to the module's WiFi, the status line counts the seconds.
- The configuration editor knows the Renault Kangoo 3 E-Tech and more settings of the Zoe Ph2.

### Fixed

- Connecting to the module's WiFi sometimes got stuck until the app was restarted.
- Live data appears sooner after connecting.
- The vehicle list and notifications are no longer lost, and switching quickly between vehicles no longer mixes up values.
- When the direct connection to the module drops, the app reconnects instead of showing old values.
- "Ignore certificate errors" now applies throughout the app.
- Less battery use.
- Module setup: mobile data stays selectable even when the module does not answer.
- Shortcuts no longer restart the app when it is already running.
- If the app cannot start, it shows an error page with "Try again" instead of hanging.

## 2.3.5

### New

- **Customisable home screen widgets**: every widget now has settings of its own, chosen when it is placed and changed later by editing the widget. Choose which three readings it shows (range, time to full, battery, cabin or outside temperature, charge power, odometer, 12 V battery, doors, charge limit), its theme (dark, light, following the system or the app's own theme), an accent colour (by state of charge, the app's, the vehicle's or a colour of your own), how the state of charge is drawn (arc, ring, bar or the number alone), estimated or ideal range, and what a tap opens (overview, vehicle, map, charging, battery, climate scheduler, trips or charge logs). There are new widget sizes as well.
- **Dashboard buttons on a grid**: each of the ten buttons now has a fixed place on the 2×5 grid – an empty place stays empty instead of its neighbours moving up. Press and hold a button and drag it to another place to move it or swap two buttons; let go where it is to choose a different command, as before. If you'd rather not have the gaps, switch on *Spread buttons evenly* in the dashboard configuration, and a row's buttons share its width.
- **Views on buttons**: any view under *More* – timeline, trips, charge logs, climate scheduler, console, module configuration and every other – can be put on a dashboard button, and then opens with a tap, even without a connection to the vehicle.
- **Preconditioning and 12 V boosts in the timeline**: with an up-to-date PyOVMS server, preconditioning and charging the 12 V battery through the DC/DC converter appear as entries of their own inside the stop they happened in – with the cabin temperature, the 12 V voltage and what they cost the traction battery. Preconditioning that charged the 12 V battery as well is one entry showing both, each on a line of its own. They are recognised from the module's standard metrics, so for every vehicle integration that reports them. The filters at the top hide trips, charges or these events one by one.
- **Charging locations on the map**: *show charge points* now groups the sessions by place. Zoomed out, nearby places merge into one marker with the number of sessions, and a tap on it zooms in until they come apart; markers no longer sit on top of each other. Fast chargers (DC) are orange with a bolt, AC places blue, and the badge counts the sessions there. A tap on a place shows the count, the energy charged, the peak power and every session there.
- **More readings for the dashboard cards**: the detail fields now offer every standard metric of the module – including cell voltages and temperatures, the module, network and server status – and, under *Vehicle-specific*, the metrics your vehicle's own integration reports. A metric you add yourself takes a short name, a unit and an icon, set under its path; without a short name it sits on the vehicle status card as compactly as the other readings. The fields are kept per vehicle – the ones you edit are the selected vehicle's.
- **A vehicle status card of your own**: the state-of-charge card no longer carries a heading, and its icon now stands right in front of the state of charge. Under dashboard fields → *Vehicle status* you edit the card itself, exactly as the dashboard will show it: add readings – range, temperature, power, charging loss, charge times or any other metric, vehicle-specific ones included – then tap one to make it small, medium or large, put it beside the state of charge or under the bar, and set when it appears: parked, driving, charging or generating. Press and hold a reading to drag it to another place. A tap on the state of charge sets its size and its icon. Every vehicle has a card of its own – the one you edit is the selected vehicle's. The charge log button has left the card; put *Charge logs* on a dashboard button instead.
- **Restore the dashboard fields**: every tab of the dashboard fields has a button that puts it back to the defaults for the selected vehicle.
- **Vehicle PIN in the module setup**: the setup wizard now asks for the PIN the module wants before locking, unlocking and valet mode. Without it a freshly set-up module refused those commands.

### Fixed

- **Moving dashboard fields**: moving a field no longer brings a white bar up from the bottom of the screen – the field floats under the finger as a card.
- **Charge location**: the charge point on the map is now a pin standing above its spot – when the car is still parked there, the two symbols no longer cover each other.
- **Charge curve**: the temperature scale under the charge curve now shows three round values – the numbers at its top and bottom no longer sit on top of each other.
- **Trips and charges scroll smoothly**: the next page is now loaded before the end of the list is reached, instead of the list stopping at the bottom and waiting under a spinner. When a page cannot be loaded, a button under the list tries again.
- **Map on a tablet**: the trips button on the map closes the trip list beside the map again, instead of opening it once more.

## 2.3.4

### New

- **Timeline** (More → Timeline): trips and charges together in one list, sorted by date and grouped by day. Trips show their map preview, charges the energy added and the SoC gained; in between, how long the vehicle stood parked and what the battery lost meanwhile. A trip under way sits on top, and an entry can be deleted with a swipe to the left.

### Fixed

- **Charge logs**: a session whose starting SoC the server did not record no longer reads as a charge from 0 %. A charge that is still being recorded can no longer be swiped away, since deleting it ended its recording. A session that ends below its starting SoC shows the loss as "−2.0%" rather than "+-2.0%".
- **Trips and charge logs**: an entry already deleted elsewhere – in the timeline or on another device – no longer comes back with an error when swiped away. The charge log no longer lists an entry twice when a charge starts while scrolling, and "In progress" is shown only for a charge that is being recorded.
- **Trips**: map previews now load on a self-hosted server with a self-signed certificate too, and *Clear Map Cache* clears them as well.

## 2.3.3

### New

- **Trips under way** now appear above the trip list, with distance, duration and consumption so far; the detail view shows the route so far and updates by itself.
- **Cellular** (More → Module configuration): the SIM PIN, APN, DNS, network type, GPS and GPS while parked can now be set in the app rather than only in the parameter editor. A corrected PIN lifts the lock-out a wrong one left behind. On firmware that supports them, the IP version and the firewall can be set as well. GPS and the clock from GPS are also under **Autostart**, beside the modem.
- **Power management** and — on the smart EQ and Think City — the **TPMS sensor mapping** on the vehicle page; **theft and valet alerts** under notifications; the **time of the automatic update** on the firmware page; advanced options for the server connection.
- The setup wizard switches on **GPS** and the **clock from GPS** on a module with a modem.
- The **parameter editor** knows the settings of the Toyota bZ4X/Subaru Solterra, more of the smart EQ, Twingo 3, Volt/Ampera and MG, and has corrected defaults for the server intervals.

### Fixed

- A burst of incoming readings — right after connecting, for instance — rewrote the home screen widget several times over with the same values. That used up the system's daily widget refresh budget, after which the widget stopped updating.
- The firmware page could name an update server as the default that the module does not use; it now shows the module's own default, such as `api.openvehicles.com`.
- The parameter editor could fill in a default meant for a different firmware — a 120 s keepalive instead of 1740 s, for instance. Defaults now follow the firmware on the module, and the app asks the module when its version is not known yet. Settings the module's firmware does not read are marked.
- The firmware upload from the phone is no longer offered on firmware that cannot take it — it used to hang there; the page now explains why it is missing.
- Switching vehicles emptied the notification list for good. It is now kept: it shows the notifications of all your vehicles, each with its vehicle's name, and can be filtered by vehicle. Pushes received while the app was closed or in the background now appear in it as well.

## 2.3.2

### New

- **Live log** (More → Module configuration, while connected to the module's own Wifi): the module's log as it is written, with a filter, a pause, and a button that saves it on the phone or shares it — for chasing a problem while standing next to the car. The app records it from the moment it connects, so what happened just before you opened the page is there too.

### Fixed

- A firmware update that went through was sometimes reported as failed while the module was already restarting into the new version.

## 2.3.1

### New

- **Set up your module from the app** (More → Module configuration). What used to need the console or the module's own web page is now a settings page in the app: Wifi, time zone, what starts at boot, vehicle type and PIN, server connection, notifications and logs. Every setting explains what it does and shows the factory default.
- **Wifi**: see how the module is connected, switch modes, manage the known networks and the module's own hotspot.
- **Time & zone**: pick the module's time zone by region, so its logs and notifications carry the right time.
- **Locations**: create and edit the places the module recognises — home, work, your charger — and what should happen when the car arrives or leaves.
- **Diagnostics**: restarts and crashes, network and mobile status, SD card — with the matching actions right beside them.
- **Firmware update** from the app: check for a new version, install it with a progress display, choose between the stable and the edge channel, and go back to the previous version if needed. Connected to the module's own Wifi, you can also install a firmware file from your phone.
- **Log files**: choose how much the module logs and keep the log on its SD card. Connected to the module's own Wifi, you can view, filter, download and delete the log files.
- The list of **all configuration parameters** is now found under Module configuration.
- **Layout editor**: an optional grid — switch it on in the tools, and the elements you drag snap into line by their centre.
- **Tidier map and editor**: the buttons over the map and over the vehicle fold away to a single button and fade in when you need them; after use they fold back by themselves.
- Short introductions when you open one of the new pages for the first time.

### Fixed

- The app starts noticeably faster; the map loads afterwards and still opens on your vehicle.
- The route trail is recorded even while the map is not open, and a long trail no longer slows the map down.
- The map sometimes stayed zoomed out on the whole world after the start.

## 2.3.0

### New

- **Easier first setup**: the app asks whether you already have an account and takes care of the rest.
- **Getting-started guide** in the app (Settings → Support), step by step, with the button for each step in place.
- **Backup and restore**: save all your settings and your own vehicle images as a file you can keep or share.
- **Cloud backup** of your settings on your OVMS server, if it supports it (PyOVMS 2.4 or newer) — automatically whenever something changes, if you want. After signing in on a new phone, the app offers to restore them.
- **Support for older OVMS servers** that use the original V2 protocol.
- **Favorite commands** on the console screen, one tap away.
- **Your vehicle on the map**: choose the icon and the color of the marker.
- **Short introductions** when you open a screen for the first time, pointing at what is easy to miss.
- Values are no longer shown with more decimals than the car reports.
- More known settings for the NIU GT Evo and the Renault Zoe (2nd generation).

### Fixed

- Signing in without a password on newer OVMS servers (PyOVMS 2.2 or newer).
- Entering the two-factor code timed out too early.
- Crash after restoring a backup.
- Home screen widgets after restoring a backup.
- Most error messages are now translated.

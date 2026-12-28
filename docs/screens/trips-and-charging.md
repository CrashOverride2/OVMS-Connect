# Trips, charging and history

What a PyOVMS server records about your car. With a plain MQTT broker or a V2 server these entries
are not in the menu. All screens: [overview](README.md).

**Nothing recorded?** Switch on *Trip tracking*, *Charge logging* and *History* under
*Config* → [*PyOVMS Configuration*](module.md#pyovms-configuration).

## Vehicle Trips

<p>
  <img src="../images/trips.webp" width="230" alt="Trip statistics with a chart">
  <img src="../images/trips-list.webp" width="230" alt="List of trips with map previews">
  <img src="../images/trip-details.webp" width="230" alt="One trip with its route and figures">
</p>

<sub>Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors</sub>

Open *More* → *Trips*, or *Vehicle Trips* in the map tools.

| Area | Content |
| --- | --- |
| Current trip | appears while you drive and is updated every 30 seconds |
| Totals | number of trips, distance, duration, longest and shortest trip, busiest day, energy |
| Chart | *Daily*, *Weekly* or *Monthly*. Tap a bar for its details |
| List | map preview, date, distance, duration, state of charge and energy; loads more as you scroll |

- Tap a trip to open its [details](#trip-details).
- Swipe a trip to the left to delete it. The app asks first.
- Pull down to reload.
- Whether days without a trip take up space in the chart is set under
  [Vehicle Data & Behavior](settings.md#vehicle-data--behavior).

## Trip Details

The route on the map with time, duration, distance, average speed, state of charge used and
consumption. Turn the phone to see map and figures side by side.

- **Share or keep a trip:** *Export as GPX* or *Export as KML* creates a file and opens the share
  menu.
- **Tiles or list:** choose under *Detail Layout* in
  [Appearance & Language](settings.md#appearance--language).
- A trip still in progress shows its figures so far and cannot be exported yet. Very short trips
  are not kept.

## Charge Logs

<p>
  <img src="../images/charge-logs.webp" width="230" alt="Charge statistics and list">
  <img src="../images/charge-details.webp" width="230" alt="One charge with its charge curve">
</p>

*More* → *Charge Logs* shows the number of charges, the energy and duration in total and on
average, a chart per month and the list of charges.

- Tap a charge to open its [details](#charge-details).
- Swipe it to the left to delete it. A charge in progress cannot be deleted.

## Charge Details

| Area | Content |
| --- | --- |
| *Charge Curve* | state of charge, power and temperature. Switch the bottom axis between *Time* and *SoC*; touch the curve for exact values |
| Figures | time, duration, energy added, state of charge gained, maximum and average power, odometer |
| *Location* | tap to see it on the map |

## Timeline

<p>
  <img src="../images/timeline.webp" width="230" alt="Timeline with trips, charges and climate events">
</p>

Everything in one list, newest first: trips, charges, preconditioning, 12 V charging and how long
the car was parked in between.

- Tap an entry to open its details.
- The chips *Trips*, *Charges* and *Climate & 12 V* show or hide entries. The app remembers your
  choice.
- Swipe to the left to delete an entry.
- If only a part could be loaded, a card says so and the rest stays visible.

## History

<p>
  <img src="../images/history.webp" width="230" alt="Chart of state of charge and outside temperature">
</p>

Charts of recorded values, up to four at the same time:

| Group | Values |
| --- | --- |
| *Main battery* | state of charge, range, battery health, capacity, voltage, current, power, temperature |
| *12V system* | voltage and current |
| *Environment* | outside and cabin temperature |
| *Vehicle* | odometer |

Choose *3 hours*, *24 hours*, *7 days*, *30 days*, *1 year* or your own period.

| Do this | To |
| --- | --- |
| Tap a curve's row | show another value |
| Tap its colored circle | change the color |
| *Add curve* / *Remove curve* | compare several values |
| Touch the chart | read exact values |
| Use two fingers | zoom and move; *Reset zoom* goes back |
| Turn the phone | see the chart full screen |

- A gap means that the car was not reachable.
- Over long periods the line shows the daily average and the band the lowest and highest value.

## If something does not load

| Message | What to do |
| --- | --- |
| *Server unreachable. Check your internet connection.* | Check WiFi or mobile data, then *Try again* |
| *The server took too long to respond.* | Try again a little later |
| *Access denied. Check your API key in the server settings.* | Sign in again under *Config* → *Server Connection* |
| *No server configured. Set one up in the server settings.* | Set up the [connection](setup.md#server--connection) |
| *This server does not offer a history yet. …* | The server needs a newer PyOVMS version |
| *No history has been recorded for this vehicle yet.* | Check that *History* is on and wait for the next drive |

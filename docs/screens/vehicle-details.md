# Vehicle details

Every value your car reports, sorted by topic. All screens: [overview](README.md).

You open these screens from the *More* tab, with a dashboard button, or by searching for a value
under *More*.

- A line only appears if your car reports that value, so your screens may show less than described
  here.
- Pull down to fetch fresh values over MQTT. Over the direct connection or a V2 server they arrive
  by themselves.
- An empty screen means the car has not sent these values yet. It may be asleep; try the
  command *Wake Up*.

## HV Battery Details

<p>
  <img src="../images/battery-details.webp" width="230" alt="Battery details with state of charge, range and voltage">
</p>

The main battery: state of charge, health (SOH), estimated and ideal range, voltage, current, power,
temperature and capacity.

Many cars also report the voltage and temperature of every single cell. You can switch these
charts between bars and a line. *View Advanced Battery Metrics* opens the
[deviations of individual cells](#advanced-battery-details).

## Advanced Battery Details

Shows how far individual cells differ from the others, and the lowest, highest and average level,
voltage and temperature of the battery pack. Useful for spotting a weak cell.

## Charging Status

<p>
  <img src="../images/charging-status.webp" width="230" alt="Charging status during a charge">
</p>

The current or last charge:

| Topic | Values |
| --- | --- |
| State | whether it is charging, phase, mode, charger type |
| Power | power, efficiency, voltage, current, current limit, charger temperature |
| Energy | energy charged and taken from the grid, now and in total |
| Targets and times | your charge and range targets, time until they are reached, time to full, charge timer |

## 12V System Details

The small 12 V battery that supplies the electronics and the module: voltage, reference voltage,
alert, current, and whether the car is charging it from the main battery. A voltage well below the
reference for a long time is a warning sign.

## Generator Details (V2G/V2H)

For cars that can feed energy back into the house or the grid: state, power, efficiency, energy,
limits and remaining time. The entry only appears if your car supports it.

## Inverter Details

Efficiency, power and temperature of the inverter, and temperature and speed of the motor.

## Trip Information

The current trip: distance, energy used and recovered, average consumption and the *Regen Share*,
that is, how much of the energy used was recovered by braking. Below are the lifetime totals.

Recorded trips are under [Vehicle Trips](trips-and-charging.md#vehicle-trips).

## Vehicle Status

<p>
  <img src="../images/vehicle-status.webp" width="230" alt="Vehicle status: locked, switched on, gear, handbrake">
</p>

| Area | Content |
| --- | --- |
| Status | locked, switched on, drive mode, gear, handbrake, valet mode, headlights, alarm, outside temperature, parked time, VIN |
| *Doors* | hood, trunk, doors, charge port |
| *Cabin & Climate* | climate control, heating, cooling, cabin and target temperature, fan |
| *Service* | distance and time to the next service |
| *Tires* | pressure, temperature, alerts and health of each tire |

The app colors tire values with fixed limits, independently of the car's own alerts:

| | Normal | Notice | Red |
| --- | --- | --- | --- |
| Pressure | 2.0–2.8 bar | 1.6–2.0 and 2.8–3.0 bar | below or above |
| Temperature | up to 40 °C | above 40 °C | |

These limits are the same for every car. The pressure that is right for yours is in its manual.

## Network Information

How the module is online: network type, provider, signal quality, IP address, and details of the
modem, SIM card and WiFi. Look here if the car keeps going offline.

## Location Details

Position, altitude, direction, speed, odometer and GPS reception as numbers, and the valet mode
area. To see the car on a map, use the [Map](map.md).

## System Information

The module itself: firmware, hardware, serial number, free memory, uptime and which servers it is
connected to. You need this information when you report a problem.

## Event Log

The last 200 events reported by the module while the app is open, for example doors or charging.
*Clear Log* empties the list.

## Vehicle-Specific Metrics

Values that only your car model has. New ones appear without an app update.

## Climate Scheduler

<p>
  <img src="../images/climate-scheduler.webp" width="230" alt="Weekly plan for preconditioning">
</p>

A weekly plan that warms up or cools down the car before you leave. The plan is stored in the
module, so it also works when your phone is off.

1. Open *More* → *Climate Scheduler*.
2. Tap a day and enter one or more times and how long the climate control should run (normally
   10 minutes).
3. Switch the scheduler on at the top. *Next scheduled:* shows the next start.

| To … | Do this |
| --- | --- |
| use the same times on other days | menu → *Copy Schedule* |
| clear one day | trash symbol on that day |
| clear everything | menu → *Clear All Schedules* |

- *The climate scheduler is not supported by your firmware version*: update the module's
  [firmware](module.md#firmware-update).
- The module goes by its own clock. Check its [time zone](module.md#time--time-zone) if the climate
  control starts at the wrong time.
- Not available through a V2 server.

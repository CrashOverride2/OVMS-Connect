# Map

Shows your car, your phone, the places where you charged and the way back to the car. All
screens: [overview](README.md).

<p>
  <img src="../images/map.webp" width="230" alt="Map with the vehicle's position">
  <img src="../images/map-charge-points.webp" width="230" alt="Map with the places where the car was charged">
</p>

<sub>Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors</sub>

## Map

Open the *Map* tab. The map starts at your car as soon as its position is known.

| On the map | Meaning |
| --- | --- |
| Vehicle symbol | where the car is. While you follow a moving car, it becomes an arrow in the driving direction |
| Vehicle track | the way driven since you started the app, also recorded while you are on another tab |
| Phone | your own position and track, while phone tracking is on |
| Route | the way from your phone to the car |
| Info symbol | where the map data comes from |

**Map tools.** The button *Map Tools* opens them; they fold away again shortly after use.
Press and hold a tool to see its name. You can hide tools you do not need under
[Map & Sources](settings.md#map--sources).

| Tool | What it does | Needs |
| --- | --- | --- |
| *Show Charge Points* / *Hide Charge Points* | see [Charge points](#charge-points) | PyOVMS server |
| *Vehicle Trips* | opens your [trips](trips-and-charging.md#vehicle-trips), on a tablet next to the map | PyOVMS server |
| *Navigate to Vehicle* | see [Finding your car](#finding-your-car) | PyOVMS server with routing |
| *Track Vehicle* / *Stop Tracking Vehicle* | keeps the car in the middle and turns the map in the driving direction | |
| *Start Phone Tracking* / *Stop Phone Tracking* | follows your phone | location permission |
| *Recenter on Vehicle / Default* | back to the start view | |

Good to know:

- You can follow either the car or the phone, not both.
- *Automatic Zoom* adjusts the zoom to the speed while following. You can switch it off or
  change it in the settings.
- Moving or zooming the map by hand ends following. During navigation your position stays
  active.
- Changing the vehicle clears the track, charge points and route.

If the app cannot find your phone, check that location services are on and that the app may use
them. If a custom map archive cannot be opened, the app shows the standard map instead.

## Charge points

The places where the car was charged last, only with a PyOVMS server. How many charges are
shown (1 to 100, normally 10) is set under *Map & Sources* → *Charge Points on Map*.

- Charges within 100 m count as one place. Above 22 kW peak power it is marked *Fast charger
  (DC)*, otherwise *AC charging*.
- When you zoom out, nearby places are combined into groups. Tap a group to zoom in.
- Tap a place to see how often you charged there, how much energy you got and when you were last
  there. Tap a charge in the list for its [details](trips-and-charging.md#charge-details).

## Finding your car

From your phone to the parked car:

1. Tap *Navigate to Vehicle* and choose *Car*, *Bicycle* or *Walking*. The app draws the route.
2. Open the same sheet again and choose *Start Navigation*. The map follows you and the screen
   stays on.
3. The bar shows the next turn, the distance to it, the remaining distance and the arrival time.
4. If you leave the route, a new one is calculated automatically.
5. At the car, navigation ends with *Arrived!*. To stop earlier, use ✕ or *Stop Navigation*.

*Clear Route* removes the line.

| Message | What to do |
| --- | --- |
| *No vehicle location available.* | The car has not reported a position yet; check that GPS is on in the [module](module.md#cellular) |
| *Could not get current location: …* | Allow location access for the app |
| *No route found between your position and the vehicle with this profile.* | Try another profile |
| *Routing failed: …* | Check the connection and try again |

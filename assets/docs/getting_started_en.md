# From the box to the app

This guide covers the whole path once: new OVMS module, phone, working
connection. Allow about ten minutes. You need neither prior knowledge nor a
computer — whatever would otherwise have to be copied by hand is generated and
written by the app itself.

> **Which way is mine?** With an account on the PyOVMS server Turboserv
> (`turboserv.0-c.de`), whether you have one or are about to create it, the
> five steps below are the whole path. If you run your own MQTT broker or an
> OVMS V2 server, the app connects to it under *Other server*, and you set the
> module up through its own web interface — see *If you would rather do it by
> hand* at the end.

## What you need

- An OVMS module in factory condition (V3.3 or Lilygo)
- Your phone with this app
- The name and password of a home WiFi that reaches the parking spot — or a
  SIM card, if your module has a modem

## 1. Create an account

[[anchor:register]]

Create an account on Turboserv and confirm the email. You choose the **account
password** here, your login to the server in this app and in a browser.

[[action:register]]

> **Do this on your normal network.** Registering needs the internet. The
> module's WiFi is the app's job later — and only the app uses it, so your
> phone keeps the connection it has.

## 2. Sign in to the app

[[anchor:login]]

Sign in with the same account. The app fetches its own access as you do: there
is no key to copy and nothing to type twice.

[[action:login]]

If the account has no vehicle yet, the app takes you straight on to the module
setup. Fit the module first, as described in step 3.

## 3. Fit the module

If your module has mobile data, insert the SIM card first. Then plug the module
into the OBD socket. It is almost always in the driver's footwell, under the
steering wheel.

The module starts on its own and opens its own WiFi network after about a
minute.

## 4. Set the module up

[[anchor:setup]]

The wizard takes over from here. You give the vehicle a name, and it registers
the vehicle on the server.

[[action:setup]]

The app then joins the module's WiFi — all you do is confirm the prompt your
phone puts up. If that fails, the wizard shows the credentials and you join by
hand: network `OVMS`, password `OVMSinit`. These are the firmware's factory
defaults.

The wizard then asks for four things:

- **The vehicle.** The list of vehicle types comes from the module itself and
  depends on its firmware. Search by name or code. If your car is missing,
  choose *Not in the list*. The wizard takes units and time zone from the app
  and the phone.
- **How the module gets online.** SIM card, home WiFi, or both. You can scan
  for your home WiFi. For the SIM you need your provider's **APN**; left empty
  it writes "internet", which suits most ordinary cards. An IoT or business SIM
  usually has its own.
- **The module password.** It is already filled in. Save it and tick *I have
  saved this password*.
- **The vehicle PIN.** At least four digits of your own choosing. The module
  asks for it to lock and unlock the car and for valet mode.

*Configure module* writes all of it to the module, with a progress display. The
module then restarts and connects over your home WiFi or the SIM card.

> From the restart on, the module's own WiFi is named after your vehicle's ID
> and uses the module password. The app fills both in for you, so you can
> connect to the car directly later on even with no network around.

## 5. Did it work?

Allow one to two minutes after the restart before the car reports in. Three
places show how far it got:

1. **In the app**: the vehicle appears and shows a state of charge. Then you
   are done.
2. **On the server's web interface** (`turboserv.0-c.de`): the vehicle is
   listed as `Online (V3)`. If it says `Offline`, the module is not reaching
   the server — usually because of the WiFi.
3. **On the module itself** (`http://192.168.4.1`, user `admin`): if it is
   connected to the internet but the server does not see it, the credentials
   are usually wrong.

## If something goes wrong

- **The wizard cannot find the module.** Usually it is still starting up —
  give it a minute and try again. If it has been set up before, its network is
  no longer called `OVMS`: open *Module already set up? Enter its network* and
  enter its current network and password.
- **The module asks for its password during setup.** Then it has been
  configured before. Enter the existing module password, or choose *Reset to
  factory settings*. That erases its entire configuration and is the better
  choice for a second-hand module.
- **The phone asks for the local network permission.** Grant it — without it
  the system discards the app's requests silently and the module looks dead.
  Once refused, it can be granted later: on Android under *Settings → Apps →
  OVMS Connect → Permissions*, on iOS under *Settings → Privacy & Security →
  Local Network*.
- **The module's WiFi does not appear.** Wait about a minute. Some cars cut
  power to the OBD socket after standing for a while — open a door or switch
  the ignition on briefly.
- **The vehicle stays offline.** Check whether your WiFi actually reaches the
  place where the car is parked. That is the most common cause.
- **Changing WiFi or SIM later.** Do that under *More → Module Configuration*,
  on the *WiFi* and *Cellular* pages.

## The passwords at a glance

Several passwords turn up at once and are easy to confuse:

- **Account password** — your login to the server, in this app and in a
  browser. You choose it when you register.
- **Module password** — protects the module's web interface. The app suggests
  one and writes it in; **this is the one you have to keep.**
- **Vehicle PIN** — the module asks for it to lock and unlock the car and for
  valet mode. The app asks every time and does not store it; **remember it.**
- **Home WiFi password** — you already know it.
- **The module's server password** — the app generates it and enters it on both
  sides. You do not need it.

> A new module has **no** module password. Until one is set, anyone within
> radio range can open its web interface — and control the car through it.
> That is why the wizard sets one.

## If you would rather do it by hand

The module carries a setup wizard of its own (`http://192.168.4.1`, user
`admin`, password initially empty). It covers the module password, WiFi and the
firmware update.

Two things matter there:

- Its step 4 configures **Server V2**. The path described here runs over
  **Server V3 (MQTT)**, which you have to add afterwards under
  *Config → Server V3 (MQTT)* — without it the app stays empty. The app can
  also talk to a V2 server directly. That is a server type of its own: you pick
  it under *Config → Server Connection → Other server*, and it needs none of
  the steps above.
- Turn your password manager off while logging in to the module. Some browsers
  fill the vehicle ID in as the username; the correct one is `admin`.

The values for Turboserv are generated by the *Add Vehicle* wizard on
`turboserv.0-c.de`.

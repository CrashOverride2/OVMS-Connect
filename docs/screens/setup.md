# Setup and account

From the first start to a working connection. All screens: [overview](README.md). If you have a new
module in front of you, start with the guide
[From the box to the app](../getting-started.md).

## Welcome

<p>
  <img src="../images/welcome.webp" width="230" alt="Welcome screen with the ways to start">
</p>

The app shows this page as long as no server is set up:

| Choose | If |
| --- | --- |
| *I have an account* | you have an account on Turboserv, the preset server → [Sign in](#sign-in) |
| *I'm new here* | you have no account yet. The app shows the three steps: module, account, setup |
| *Other server* | you use another service or your own server → [Server & Connection](#server--connection) |
| *Restore from a backup file* | you are moving from another phone → [Backup and restore](../backup.md) |
| *Read the guide* | you want to read first → [Getting Started](#getting-started) |

**Which type of server do I have?**

| Type | What it is |
| --- | --- |
| [PyOVMS](https://github.com/CrashOverride2/PyOVMS) | an account with a list of vehicles, trips, charge logs and push notifications. Turboserv is one |
| MQTT | a plain message broker; live values and commands |
| OVMS V2 | the original OVMS server; one vehicle ID and password per vehicle |

The differences are listed under
[What works with which server](README.md#what-works-with-which-server).

## Getting Started

The [guide](../getting-started.md) from the unpacked module to the connection, with buttons where you need them: *Create an
account*, *Sign in* and *Set Up a New Module*. You can open it again at any time under
*Config* → *Getting Started*. From there, *Show Hints Again* brings back the small hints that
explain a screen the first time you open it.

## Sign in

<p>
  <img src="../images/sign-in.webp" width="230" alt="Sign in with username and password">
  <img src="../images/sign-in-code.webp" width="230" alt="Entering the code for two-factor authentication">
</p>

Enter the username and password of your PyOVMS account. Password managers work here.

- *Sign in with Passkey* signs you in without a password. You create the passkey in the server's web
  interface first. For your own server, see [Passkeys](../webauthn-self-hosted.md).
- If your account uses two-factor authentication, the app asks for the six-digit code.
- *No account yet? Create one* opens the registration in the browser.

The app creates its own access key for this phone and does not keep your password.

If there are backups on the server, the app offers to restore one (*Later* or *Restore*). Then
[Your Vehicles](#your-vehicles) opens.

## Server & Connection

<p>
  <img src="../images/server-connection.webp" width="230" alt="Server settings">
</p>

Open it with *Other server* on the welcome page, or later under *Config* → *Server Connection*.

1. Choose the *Service*. Turboserv, Dexters Web and OpenVehicles are preset; you only need your
   login. For anything else choose *Other server*.
2. With *Other server*, enter the address and choose the type: *PyOVMS Server (recommended)*,
   *Standard MQTT Broker* or *OVMS V2 Server (TCP)*.
3. Enter your login. A V2 server wants the *Vehicle ID* and the *Vehicle server password* instead.
4. Tap *Sign In & Set Up* or *Save & Connect*.

*Connection details* holds the technical options for your own server:

| Option | Meaning |
| --- | --- |
| *Port* | normally 1883, or 8883 with TLS; for V2 6867, or 6870 with TLS |
| *Use TLS/SSL* | encrypts the connection. Recommended for any server on the internet |
| *Ignore SSL Certificate Errors* | only for a certificate you signed yourself, as it removes the protection against forged servers |

After the first connection the app takes you to
[Vehicle Management](settings.md#vehicle-management) to add your vehicle. The password field is
always empty when you open the page; that does not mean the password is lost.

A V2 server gives the same answer for a wrong vehicle ID and a wrong password, so check both.

## Your Vehicles

<p>
  <img src="../images/your-vehicles.webp" width="230" alt="Vehicles of the account with their status">
</p>

The vehicles in your PyOVMS account. The page opens after sign-in, and later under
*Config* → *Vehicle Management* → *Vehicles on the Server*.

- Tick the vehicles you want in the app and add them. New ones are already ticked.
- The status shows whether the module is online.
- *Set Up a New Module* starts the [wizard](#set-up-a-new-module). For an account without vehicles
  it opens by itself.
- **Trash symbol:** *Delete from the server* permanently deletes the vehicle with its trips and
  charge logs. To prevent mistakes, you have to type the vehicle ID. To remove a car only from this
  phone, use [Vehicle Management](settings.md#vehicle-management).

## Set Up a New Module

The wizard prepares a new OVMS module for you. You need a PyOVMS account and must be near the car
with the module plugged in.

<p>
  <img src="../images/setup-name.webp" width="230" alt="Step 1: name">
  <img src="../images/setup-network.webp" width="230" alt="Step 3: vehicle type and network">
  <img src="../images/setup-passwords.webp" width="230" alt="Step 3: module password and PIN">
</p>

**1. Name.** Give the vehicle a name. The app creates a vehicle ID and a server password from it;
you find both under *Credentials*. *Register vehicle* adds the car to your account.

**2. Connect.** *Connect to the module* joins the module's WiFi; your phone asks for permission.
Only the app uses this WiFi, so your phone stays online.

- If joining fails, the page shows the network and password, so that you can join in the phone's
  WiFi settings. Then tap *I have joined — continue*.
- If the module was already set up, use *Module already set up? Enter its network*. You can keep its
  settings, if you know the module password, or reset it to factory settings. A reset deletes the
  whole module configuration.

**3. Settings.**

| Card | What to enter |
| --- | --- |
| *The vehicle* | your car model, or *Not in the list*. Units and time zone are filled in |
| *How the module gets online* | *SIM card*, *Home WiFi network* or both. For a SIM card, your provider's APN if you know it |
| *Module password* | is suggested. Save it in a safe place and tick *I have saved this password* |
| *Vehicle PIN* | at least four digits. The module asks for it when locking, unlocking and for valet mode. The app does not store it, so remember it |

**4. Writing.** *Configure module* transfers everything and shows the progress. Then the module
restarts. If something goes wrong, *Back to the settings* keeps what you entered.

**5. Done.** The car is in the app. The module's WiFi is now named after the vehicle ID and uses the
module password; the app remembers both for the
[direct connection](dashboard.md#direct-connection-module-wifi).

## Backup & Restore

Open *Config* → *Backup & Restore* to save your settings, vehicles and commands to the server or to a
file, and to restore them. Details: [Backup and restore](../backup.md).

## What's New

*Config* → *What's New* lists the changes in all versions. After an update the app shows the new ones
once.

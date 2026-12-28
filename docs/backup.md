# Backup and restore

Saves how you set up the app, so that you can move to a new phone or undo a change: settings, vehicles
with their layouts, dashboard buttons and your own commands. You find it under *Config* →
*Backup & Restore*.

<p>
  <img src="images/backup.webp" width="230" alt="Backup and restore screen">
</p>

| Where to | Needs | Includes your own vehicle photos |
| --- | --- | --- |
| A file (ZIP) | nothing | yes |
| Your PyOVMS server | an account on the server | no |

The settings of the *module* are not included; they are stored in the module itself.

## What is saved

- **Look and behavior:** designs, language, font, units, map and dashboard settings, console favorites
- **Vehicles:** name, model, color, layout, dashboard fields and buttons
- **Commands:** your own commands, and changes to the built-in ones
- **Pictures:** your own vehicle photos, only in the file

**Never saved:** passwords and access keys, your server login, the module's WiFi password, and your
notifications. After restoring on a new phone you therefore sign in again.

> Your own commands are saved word for word. If you typed a PIN into a command, it is in the backup.
> Use *Requires PIN* instead.

## Backing up

**To a file:** *Export to file* creates the backup and opens the share menu. Save it somewhere safe or
send it to yourself.

**To the server:** *Create backup now*, with a label if you like. Nothing new is stored if nothing has
changed.

**Automatically:** switch on *Back up automatically* (off by default). After a change, the app uploads
a backup when you leave it. Without a connection it tries again later. The page shows when the last
automatic backup was made, or why it failed. *Device Name in Backup Lists* sets the name shown for this
phone.

For each backup on the server you can choose:

| Entry | What it does |
| --- | --- |
| *Restore…* | brings the configuration back |
| *Keep* | makes an automatic backup permanent; otherwise the oldest one is replaced at some point |
| *Save as file* | downloads it, without pictures |
| *Delete* | removes it from the server |

The server normally keeps 10 automatic backups per device and 10 manual ones per account.

## Restoring

1. Choose a backup on the server, or a file with *Import from file*.
2. Select what to restore: *Settings*, *Vehicles*, *Commands*. *Remove vehicles that are not in the
   backup* is off, so your current vehicles stay.
3. Read the notes in the dialog, for example about changed server addresses, and confirm.
4. A report shows what was restored and what is still missing, such as pictures or the password of a
   V2 vehicle.

- If something goes wrong, your previous configuration stays as it was.
- Vehicles you already have are updated and keep their passwords. Your own commands are replaced, not
  combined.
- The app's server connection does not change.
- **Files are treated with care:** from a file, the app does not take over connection addresses for
  vehicles you already have, or the option to run links without asking. Otherwise someone else's file
  could send your passwords to a foreign server.

**On a new phone:** choose *Restore from a backup file* on the welcome page, or sign in. If your account
has backups, the app offers them by itself.

## Problems

| Message | What to do |
| --- | --- |
| *This server does not support configuration backups.* | Use a file |
| *No backups on the server yet.* | Create one with *Create backup now* |
| The server storage is full or has too many manual backups | Delete old backups |

The document format and the server's API are described under
[Configuration backup format](technical/config-backup-format.md).

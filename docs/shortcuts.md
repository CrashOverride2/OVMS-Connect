# Shortcuts and automations

Run vehicle commands without opening the app first:

| Way | Platform |
| --- | --- |
| Shortcut on the home screen | Android 8.0 or later |
| *Shortcuts* app and Siri | iOS |
| Link `ovmsconnect://execute`, for example from Tasker or MacroDroid | Android, iOS |

The app explains the topic under *Config* → *Automations & Shortcuts*.

## Home screen shortcuts (Android)

1. Open *More* → *Vehicle Commands*.
2. Choose *Add to Home Screen* at the command.
3. For commands with a PIN, enter it. It is stored with the shortcut.
4. Choose a name and an icon.

The shortcut always controls the vehicle that was active when you created it, and runs without asking.

> With the PIN stored, anyone who can use your unlocked phone can also unlock your car. Think twice
> before creating such a shortcut.

iOS does not allow apps to create such shortcuts; use the *Shortcuts* app there.

## Shortcuts app and Siri (iOS)

After installation you find the actions under "OVMS" in the *Shortcuts* app. Their names are English. The
device must be unlocked.

| Action | Input | Ready to use with Siri |
| --- | --- | --- |
| Lock Vehicle, Unlock Vehicle | PIN | yes |
| Wake Up Vehicle | | yes |
| Start Climate Control, Stop Climate Control | | yes |
| Start Charging, Stop Charging | | yes |
| Enable Valet Mode, Disable Valet Mode | PIN | yes |
| Execute OVMS Command | vehicle ID, command name, command, PIN | yes |
| Charge Cooldown | | no |
| Trigger Homelink 1, 2, 3 | | no |

For your own commands, use *Execute OVMS Command* with the command's name. If the app is not running and
cannot be woken in time, the action asks you to open it.

## Links for other apps

```
ovmsconnect://execute?command=wakeup&background=true
```

| Parameter | Meaning |
| --- | --- |
| `command` | OVMS command, for example `stat` or `wakeup` |
| `commandName` | name of one of your own commands; takes precedence over `command`, upper and lower case do not matter |
| `vehicle` | ID of a saved vehicle; without it, the active one |
| `pin` | PIN for commands that need one; better leave it out, and the app asks |
| `background` | `true` closes the app again after the command (Android) |
| `sig` | signature; only set by the app itself |

Spaces and special characters must be URL-encoded (a space is `%20`). If a link names another vehicle, the
app switches to it and stays there.

**Examples**

```
ovmsconnect://execute?command=stat&background=true
ovmsconnect://execute?vehicle={vehicleId}&command=climatecontrol%20on&background=true
ovmsconnect://execute?commandName=Climate%20On&background=true
```

**Tasker, MacroDroid and others (Android)**

| Field | Value |
| --- | --- |
| Action | `android.intent.action.VIEW` |
| Data | `ovmsconnect://execute?command=wakeup&background=true` |
| Package | `com.CrashOverride.OVMS` |

For an automation to run without you, *Run shortcut links without asking* must be switched on. Read the
next section first.

## Why the app asks

Any app and any web page can open such a link. That is why the app asks first: *Run command from link?*
The dialog names the vehicle and the command, and for your own commands also their text.

These run without asking:

- Shortcuts the app created itself. They are signed.
- All links, if you switch on *Run shortcut links without asking* under *Config* →
  *Vehicle Data & Behavior*. **Then a foreign link can trigger commands as well.**

If you change one of your own commands or reset the app, an old shortcut asks again. Create it anew.

**PIN.** `lock`, `unlock`, `valet` and `unvalet` need a PIN, as do your own commands with *Requires PIN*.
Do not write it into the command text. If it is missing, the app asks for it; a command running without the
app on screen fails.

## What happens when a command runs

1. The app connects if necessary, with up to three attempts.
2. It changes to the vehicle, if one was named.
3. It sends the command and waits for the answer.
4. The result appears as a notification: "Command Executed" or "Command Failed".

A command also counts as failed if the module refuses it or does not answer.

## Problems

| Problem | Solution |
| --- | --- |
| The app asks at every automation | Switch on *Run shortcut links without asking* |
| An old shortcut asks again | Your own command was changed; create the shortcut again |
| Command not found | `commandName` must match the name of your command |
| The vehicle does not change | Only saved vehicles can be used |
| A link is refused | It contains a line break or another control character |
| Timeout | The module cannot be reached or is asleep |

## For developers

Test over USB:

```bash
adb shell am start -a android.intent.action.VIEW -d "ovmsconnect://execute?command=stat"
```

The signature covers the vehicle, the command name and the command text. Shortcuts from older app versions
are signed again when the app starts. Widgets use a second link, `ovms://vehicle?id={vehicleId}`, which
changes to a saved vehicle and runs no command. A PIN with spaces is refused, and so are control characters
in `command`, `commandName`, `vehicle` or `pin`.

| File | Purpose |
| --- | --- |
| [command_execution_service.dart](../lib/core/services/command_execution_service.dart) | runs commands and reports the result |
| [shortcut_token_service.dart](../lib/core/services/shortcut_token_service.dart) | signs and checks links |
| [shortcuts_manager_service.dart](../lib/core/services/shortcuts_manager_service.dart) | creates Android shortcuts and re-signs old ones |
| [ShortcutsHelper.kt](../android/app/src/main/kotlin/com/example/ovms_app/ShortcutsHelper.kt) | the Android side |
| [shortcuts_channel.dart](../lib/platform_channels/shortcuts_channel.dart) | connects App Intents and Dart |
| [ExecuteOVMSCommandIntent.swift](../ios/Runner/AppIntents/ExecuteOVMSCommandIntent.swift) | iOS App Intents |

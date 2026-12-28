# Passkeys with your own PyOVMS server

What a self-hosted PyOVMS server and the app need for signing in with a passkey. You can skip all of this:
signing in with username and password always works.

## What the app can do

| Sign-in | Where |
| --- | --- |
| Without a password | *Sign in with Passkey* on the sign-in page and under *Server Connection* |
| Passkey as a second factor | after username and password, if the account requires it |

The app does not create passkeys. You do that in the server's web interface.

## What you need

- HTTPS with a certificate the device trusts
- A fixed domain name, here `ovms.example.com`
- One association file per platform on the server
- For iOS, additionally your own build of the app

| | Official app | Own build |
| --- | --- | --- |
| Android | an association file with the official app's fingerprint is enough | association file with your own fingerprint |
| iOS | not possible: the app only knows the domains built into it | add the domain to the project |

## Server

### WebAuthn settings

Set the relying party ID and the origin on the server; see the [PyOVMS documentation](https://github.com/CrashOverride2/PyOVMS). The ID is the domain
name without protocol and port, the origin the full address (`https://ovms.example.com`). The app sends the
server address as `Origin`.

### Android: assetlinks.json

Available at `https://ovms.example.com/.well-known/assetlinks.json`:

```json
[{
  "relation": [
    "delegate_permission/common.handle_all_urls",
    "delegate_permission/common.get_login_creds"
  ],
  "target": {
    "namespace": "android_app",
    "package_name": "com.CrashOverride.OVMS",
    "sha256_cert_fingerprints": ["{SHA256_FINGERPRINT}"]
  }
}]
```

To see the fingerprint of your own build:

```bash
keytool -list -v -keystore /path/to/keystore.jks -alias {alias}
```

If Google Play signs the app, use the fingerprint from the Play Console, not that of the upload key.

### iOS: apple-app-site-association

Available at `https://ovms.example.com/.well-known/apple-app-site-association`, without a file extension:

```json
{
  "webcredentials": {
    "apps": ["{TEAM_ID}.com.CrashOverride.OVMS"]
  }
}
```

For your own build, use its bundle ID here.

### Serving the files

Both files must be reachable over HTTPS, without sign-in and without a redirect, with
`Content-Type: application/json`:

```bash
curl -i https://ovms.example.com/.well-known/assetlinks.json
curl -i https://ovms.example.com/.well-known/apple-app-site-association
```

## App

### Android

Nothing to change in the project. A build with its own app ID needs that ID in `assetlinks.json` too.

### iOS

1. Add the domain in [ios/Runner/Runner.entitlements](../ios/Runner/Runner.entitlements):

   ```xml
   <key>com.apple.developer.associated-domains</key>
   <array>
     <string>webcredentials:ovms.example.com</string>
   </array>
   ```

2. Choose your own team in Xcode. *Associated Domains* must be enabled for the app ID.
3. Build and install the app again. iOS reads the association during installation.

## Trying it out

1. Create a passkey in the server's web interface that allows passwordless sign-in.
2. Enter the server in the app and choose *Sign in with Passkey*.
3. Confirm the passkey. If the account requires another factor, the app asks for it.

## Problems

| Message in the app | Cause |
| --- | --- |
| *This device has no passkey for this server. …* | no passkey on the device, or the association between app and domain is missing |
| *No passkey is registered for passwordless login on this account. …* | the server knows no matching passkey |
| *The server could not start passkey authentication.* | WebAuthn is not set up on the server, or set up wrongly |
| *This passkey is not registered as a second factor for this account. …* | use another passkey |
| *The passkey request expired or was invalid. …* | try again |
| *Passkey authentication was cancelled.* | the dialog was closed |

If the association is missing, check the app ID, the fingerprint or team ID, the `Content-Type`, and that
there is no redirect in between.

## Interface

The app uses these endpoints. Implementation:
[`pyovms_api_service.dart`](../lib/core/services/pyovms_api_service.dart).

| Purpose | Call |
| --- | --- |
| Session for passwordless sign-in | `GET /profile/webauthn/login` |
| Passwordless sign-in | `POST /profile/webauthn/auth/begin`, `POST /profile/webauthn/auth/complete` |
| Second factor | `POST /profile/login/webauthn/begin`, `POST /profile/login/webauthn/complete` |

From the answer to `begin` the app reads `publicKey` with `rpId`, `challenge` and `allowCredentials`. It
sends `complete` JSON with `csrf_token` and `credential`.

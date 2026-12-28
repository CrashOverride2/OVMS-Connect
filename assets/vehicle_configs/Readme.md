# Vehicle layouts

A layout describes what the app draws over a vehicle's picture: doors, tyres, charge port,
readings and icons. Each model has one JSON file in this folder.

The format is defined by `VehicleLayoutConfig` in
[`vehicle.dart`](../../lib/core/models/vehicle.dart). Existing files are the best examples;
[`full_layout.json`](full_layout.json) uses most of the elements and belongs to no model.

## Which layout applies

1. The user's own layout, made in the layout editor and stored with the vehicle.
2. `{modelKey}_layout.json`
3. `default_layout.json`

## Files of a model

| File | Purpose |
| --- | --- |
| `assets/vehicle_configs/{modelKey}_layout.json` | Layout |
| `assets/images/vehicles/{modelKey}/{colorKey}_side.webp` | Side view |
| `assets/images/vehicles/{modelKey}/{colorKey}_top.webp` | Top view |
| `assets/images/vehicles/{modelKey}/overlays/*.png` | Overlay images, optional |

A color key must not end in `_side`.

## Adding a model

1. Add the images. Convert PNG renders with `tool/convert_vehicle_images.py`, then run
   `tool/dedupe_vehicle_images.py`, which stores identical images once.
2. Add the model to `availableVehicleVisuals` in `vehicle.dart` with its colors and aliases.
   The aliases guess the model from a vehicle id.
3. Add its name to `getVehicleModelDisplayName` and a `vehicleModel_…` string to every ARB
   file in `lib/l10n/`.
4. List the image folder, and `overlays/` if there is one, in `pubspec.yaml`.
5. Add `{modelKey}_layout.json`.
## Coordinates

Positions and sizes are fractions from `0.0` to `1.0` of the stage, the area the picture is
fitted into. The origin is the top left. The top view's stage is 2:3, the side view's 3:2;
a picture of another shape is centred with empty margins, which count towards the
coordinates.

## Top-level keys

All keys are optional.

| Key | Type | View |
| --- | --- | --- |
| `capabilities` | object | |
| `hood`, `trunk`, `chargePort`, `headlights` | overlay | top |
| `doorFL`, `doorFR`, `doorRL`, `doorRR` | overlay | top |
| `tyres` | list of overlays | top |
| `chargeStateOverlay`, `chargeModeOverlay` | multi-state overlay | top |
| `dataPoints` / `sideDataPoints` | list of data points | top / side |
| `statefulIconPoints` / `sideStatefulIconPoints` | list of icon points | top / side |
| `tyreDataPoints` / `sideTyreDataPoints` | list of tyre readings | top / side |

The layout editor writes the `side…` and `tyreDataPoints` keys. No shipped layout uses them.

Metric names are relative and use slashes: `v/b/soc`, not the full MQTT topic.

Icons are hexadecimal codepoints of Material Symbols, such as `e897`.

## `capabilities`

Switches off what the vehicle does not have.

| Key | Default |
| --- | --- |
| `hasTpms` | `false` |
| `hasDoors`, `hasHood`, `hasTrunk`, `hasChargePort`, `hasHeadlights` | `true` |

## Overlay

Shows whether a part is open or active.

| Key | Default | Meaning |
| --- | --- | --- |
| `xPercent`, `yPercent` | required | Centre |
| `widthPercent`, `heightPercent` | `0.12` | Size |
| `rotationDegrees` | none | Clockwise rotation |
| `isFullSize` | `false` | The image covers the whole stage; position and size are ignored |
| `activeStateImagePath` | none | File in `overlays/` for open or on |
| `inactiveStateImagePath` | none | File in `overlays/` for closed or off |

| Case | Drawn |
| --- | --- |
| Active, with image | The image |
| Active, no image or file missing | Built-in icon with label; nothing if `isFullSize` and no image is set |
| Inactive, with image | The image; nothing if `isFullSize` |
| Inactive, no image | Nothing |

In `tyres` the position in the list is the wheel: front left, front right, rear left, rear
right.

```json
"doorFL": {
  "xPercent": 0.5,
  "yPercent": 0.5,
  "isFullSize": true,
  "activeStateImagePath": "overlay_fld.png"
}
```

## Multi-state overlay

Picks an image by the value of a metric.

| Key | Default | Meaning |
| --- | --- | --- |
| `xPercent`, `yPercent` | required | Centre |
| `mqttTopic` | required | Metric |
| `imagePathMap` | required | Value in lower case → file in `overlays/` |
| `isFullSize` | `false` | Covers the stage; otherwise 15 % of its width |
| `visibilityTopics` | none | Shown only while one of these metrics is true |

A value without an entry uses the entry `default`; without that it shows nothing.

```json
"chargeStateOverlay": {
  "xPercent": 0.5,
  "yPercent": 0.5,
  "mqttTopic": "v/c/state",
  "isFullSize": true,
  "visibilityTopics": ["v/d/cp"],
  "imagePathMap": {
    "charging": "chargeport_orange.png",
    "done": "chargeport_green.png",
    "stopped": "chargeport_red.png"
  }
}
```

## Data point

A card with icon, label and value. Hidden while the vehicle does not report the metric.

| Key | Default | Meaning |
| --- | --- | --- |
| `xPercent`, `yPercent` | required | Top left corner |
| `mqttTopic` | required | Metric |
| `label` | required | Text |
| `iconCodepoint` | none | Icon |
| `unit` | none | Unit; temperatures follow the app's setting |
| `widthPercent` | none | Width |
| `fontSize` | `12` | Text size |
| `id` | generated | Used by the layout editor |

```json
{
  "xPercent": 0.34,
  "yPercent": 0.12,
  "label": "Motor",
  "mqttTopic": "v/m/temp",
  "unit": "°C",
  "iconCodepoint": "f842"
}
```

## Icon point

An icon that follows a yes/no metric.

| Key | Meaning |
| --- | --- |
| `xPercent`, `yPercent` | Centre |
| `mqttTopic` | Metric |
| `iconForTrue`, `iconForFalse` | Icon per state |
| `iconForNull` | Icon while the value is unknown, optional |

## Tyre reading

Pressure and temperature of one wheel.

| Key | Default | Meaning |
| --- | --- | --- |
| `xPercent`, `yPercent` | required | Centre |
| `tyreIndex` | required | `0` front left, `1` front right, `2` rear left, `3` rear right |
| `widthPercent`, `heightPercent` | none | Size |
| `fontSize` | `10` | Text size |

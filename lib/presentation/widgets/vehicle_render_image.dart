import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;

/// The longest side, in pixels, a custom vehicle photo is stored and decoded
/// at. A 48 MP photo decoded whole takes some 190 MB, and the warmer decodes
/// one per saved vehicle at start.
const int kCustomVehicleImageMaxDimension = 2048;

/// The image a vehicle screen draws for [path]: a bundled render as it is, a
/// custom photo (absolute path) decoded at most
/// [kCustomVehicleImageMaxDimension] on its longest side, never upscaled.
///
/// Every place that draws or warms a vehicle image must use this: the image
/// cache keys on the provider, so warming only helps with an identical one.
ImageProvider vehicleRenderImage(String path) {
  if (!p.isAbsolute(path)) return AssetImage(path);
  return ResizeImage(
    FileImage(File(path)),
    width: kCustomVehicleImageMaxDimension,
    height: kCustomVehicleImageMaxDimension,
    policy: ResizeImagePolicy.fit,
    allowUpscaling: false,
  );
}

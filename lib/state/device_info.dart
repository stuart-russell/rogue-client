import 'package:flutter/services.dart';

/// True on Amazon Fire TV devices, where the Media3 SurfaceView hybrid
/// composition layer does not render correctly (video decodes and subtitles
/// appear, but the video and Flutter controls do not). Those devices use
/// media_kit's Flutter texture path instead.
bool isFireTvDevice = false;

Future<void> detectDevice() async {
  try {
    isFireTvDevice =
        await const MethodChannel('app.rogue.client/media3')
            .invokeMethod<bool>('isFireTv') ??
        false;
  } catch (_) {
    isFireTvDevice = false;
  }
}

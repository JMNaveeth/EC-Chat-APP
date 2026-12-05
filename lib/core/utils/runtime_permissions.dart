import 'package:permission_handler/permission_handler.dart';

import 'platform_capabilities.dart';

/// Requests runtime microphone/camera/Bluetooth permissions on Android & iOS.
/// Returns `true` immediately on Windows/macOS/Linux/Web where OS handles prompts.
Future<bool> ensureCallPermissions({required bool isVideo}) async {
  if (!PlatformCapabilities.isMobile) {
    return true;
  }

  final statuses = await <Permission>[
    Permission.microphone,
    if (isVideo) Permission.camera,
  ].request();

  final micOk = statuses[Permission.microphone]?.isGranted ?? false;
  final camOk = !isVideo || (statuses[Permission.camera]?.isGranted ?? false);

  if (PlatformCapabilities.isAndroid) {
    // Best-effort for Android 12+ wireless headset routing.
    try {
      await Permission.bluetoothConnect.request();
    } catch (_) {}
  }

  return micOk && camOk;
}

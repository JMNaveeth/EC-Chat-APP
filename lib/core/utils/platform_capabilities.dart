import 'package:flutter/foundation.dart';

/// Cross-platform capability flags preventing `MissingPluginException` on
/// desktop/web platforms where mobile-only plugins are unavailable.
abstract final class PlatformCapabilities {
  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isIos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get isMobile => isAndroid || isIos;

  static bool get isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  static bool get supportsQrCameraScanner =>
      isMobile ||
      kIsWeb ||
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS);

  static bool get supportsCameraCapture => isMobile;

  static bool get supportsNativeContactPicker => isMobile;

  /// `just_audio` supports Android, iOS, macOS, and Web; Windows opens externally.
  static bool get supportsJustAudio => !isWindows;
}

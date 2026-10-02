// File: lib/core/web_device_preview.dart
import 'package:device_preview_plus/device_preview_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Phone frames for local web debugging only — never in release/profile web.
bool get laniWebDevicePreview => kIsWeb && kDebugMode;

List<DeviceInfo> get laniPhonePreviewDevices => [
      ...Devices.ios.all,
      ...Devices.android.all,
    ];

Widget laniWebPreviewRoot({required WidgetBuilder builder}) {
  if (!laniWebDevicePreview) {
    return Builder(builder: builder);
  }
  return DevicePreview(
    enabled: true,
    defaultDevice: Devices.ios.iPhone13,
    devices: laniPhonePreviewDevices,
    isToolbarVisible: true,
    builder: builder,
  );
}

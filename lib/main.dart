// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/legacy.dart';

import 'app.dart';
import 'core/app_log.dart';
import 'state/device_info.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Linux has no window handle exposed to Flutter; window_manager is used only
  // for fullscreen there. Windows keeps the raw Win32 path in fullscreen.dart.
  if (Platform.isLinux) {
    await windowManager.ensureInitialized();
  }
  // Android TV can report touch mode even while a D-pad is driving focus;
  // without this, Material buttons/switches never draw their focus state.
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  await AppLog.init();
  AppLog.installHandlers();
  if (Platform.isAndroid) await detectDevice();
  MediaKit.ensureInitialized();
  runApp(const RogueApp());
}

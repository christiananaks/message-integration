import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

import 'package:flutter_background_service/flutter_background_service.dart';

import '../model/message_snapshot.dart';

enum BackgroundTaskState { notInitialized, executing, done }

Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    iosConfiguration:
        IosConfiguration(autoStart: false, onBackground: onIosBackground),
    androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        isForegroundMode: false,
        autoStart: false,
        autoStartOnBoot: false),
  );
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  return true;
}

Timer? timer;
@pragma('vm:entry-point')
Future<void> onStart(ServiceInstance service) async {
  final bgService = BgService();

  // In this function we setup listeners here,
  // like changing background service to foreground service
  // or stop the service

  // if this check is true, the other methods such as `isForegroundService` would become callable on `service` object
  // hence you must always perform the `service is AndroidServiceInstance` check to use these other methods
  if (service is AndroidServiceInstance) {
    // listen for method invocation and execute service mode
    service.on('setAsBackground').listen((event) {
      service.setAsBackgroundService();
    });
  }

  service.on('stopService').listen((event) {
    timer?.cancel();
    timer = null;
    bgService.serviceClient.close();
    service.stopSelf().then(
          (value) => debugPrint('stopped background service'),
        );
  });

  timer?.cancel();
  timer = null;
  timer = Timer.periodic(const Duration(seconds: 10), (timer) {
    if (service is AndroidServiceInstance) {
      if (bgService.execState == BackgroundTaskState.executing) {
        return;
      }
      bgService.startTask().timeout(const Duration(seconds: 30)).onError(
            (error, stackTrace) =>
                debugPrint('Background Service: ${error.toString()}'),
          );
    }
  });
}

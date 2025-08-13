import 'package:flutter/material.dart';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

Future<bool> requestPermission() async {
  try {
    bool isGranted = (await Future.wait<PermissionStatus>(
            [Permission.phone.status, Permission.sms.status]))
        .every((status) => status.isGranted == true);

    if (!isGranted) {
      isGranted = (await [Permission.sms, Permission.phone].request())
          .values
          .toList()
          .every((status) => status.isGranted == true);
    }

    return isGranted;
  } catch (err) {
    debugPrint('_requestPermission Error: ${err.toString()}');
    rethrow;
  }
}

Map<String, dynamic> readAndroidBuildData(AndroidDeviceInfo androidInfo) {
  return <String, dynamic>{
    'brand': androidInfo.brand,
    'model': androidInfo.model,
    'androidId': androidInfo.id,
    'serialNumber': androidInfo.serialNumber
  };
}

Widget errorWidget(AsyncSnapshot<void> snapshot) {
  return AlertDialog(
      elevation: 6,
      contentPadding: const EdgeInsets.all(10.0),
      shape: RoundedRectangleBorder(
          side: const BorderSide(
              width: 2.0, color: Color.fromARGB(255, 184, 20, 8)),
          borderRadius: BorderRadius.circular(6)),
      clipBehavior: Clip.hardEdge,
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8.0),
            child: Text(
              'Operation Error :(',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
          Divider(
            color: Color.fromARGB(255, 184, 20, 8),
            thickness: 1.5,
          )
        ],
      ),
      titlePadding: const EdgeInsets.symmetric(vertical: 4),
      content: Text(
          '${snapshot.error.toString()}\n\nThis error occurred when the app tried to perform a primary task.\nTry restarting the app, if the error persists please reinstall the app and ensure to accept all required permissions on app initial launch after reinstallation.',
          softWrap: true,
          style: const TextStyle(
              fontSize: 18, fontWeight: FontWeight.w500, height: 1.5)));
}

import 'dart:async';
import 'dart:convert';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart' as sql;

import 'package:http/http.dart' as http;
import 'package:message_integration/main.dart';
import 'package:message_integration/service/background_service.dart';
import 'package:message_integration/utils/helper.dart';
import 'package:mobile_number/mobile_number.dart';

class Conversation {
  const Conversation(this.title, this.thread);

  final String title;
  final List<Sms> thread;

  Map<String, dynamic> toMap() =>
      {'title': title, 'thread': thread.map((sms) => sms.toMap()).toList()};
}

class Sms {
  const Sms(
      {required this.sender,
      required this.text,
      required this.kind,
      required this.date});

  final String sender, text, kind, date;

  Map<String, String> toMap() =>
      {'sender': sender, 'text': text, 'kind': kind, 'date': date};
}

final sMsgCache = StringBuffer();

mixin MessageSnapshot {
  final serviceClient = http.Client();
  final deviceInfoPlugin = DeviceInfoPlugin();
  var deviceData = <String, dynamic>{};
  List<SimCard> simCards = [];
  String mobileNumber = '';
  final SmsQuery query = SmsQuery();
  List<SmsMessage> messages = [];

  UploadStatus isUploaded = UploadStatus.notInitialized;

  Future<sql.Database> _getDatabase() async {
    final dbPath = await sql
        .getDatabasesPath(); // adds directory where we can create a database

    final db = await sql.openDatabase(path.join(dbPath, 'device-info.db'),
        onCreate: (db, version) {
      // database is created if does not exist
      return db.execute(
          'CREATE TABLE user_device_info(id TEXT PRIMARY KEY, brand TEXT, model TEXT, mobile_number TEXT, sim_cards TEXT) ');
    }, version: 1);
    return db;
  }

  Future<List<Map<String, Object?>>> loadDeviceData() async {
    try {
      final db = await _getDatabase();

      return await db.query('user_device_info');
    } catch (err) {
      debugPrint('Load device info failed: ${err.toString()}');
      rethrow;
    }
  }

  Future<void> readMessages() async {
    bool isGranted = await requestPermission();
    if (!isGranted) {
      throw Exception('Permission denied');
    }

    try {
      final userDeviceInfo = await loadDeviceData();
      if (userDeviceInfo.isEmpty) {
        deviceData = readAndroidBuildData(await deviceInfoPlugin.androidInfo);
        mobileNumber = await MobileNumber.mobileNumber!;
        simCards = await MobileNumber.getSimCards!;

        final db = await _getDatabase();
        db.insert('user_device_info', {
          'id': deviceData['androidId'],
          'brand': deviceData['brand'],
          'model': deviceData['model'],
          'mobile_number': mobileNumber,
          'sim_cards': jsonEncode(simCards, toEncodable: (value) {
            if (value is SimCard) {
              return {'number': value.number};
            }
            return null;
          })
        });
      } else {
        deviceData = userDeviceInfo[0];
        mobileNumber = deviceData['mobile_number'];

        simCards = (jsonDecode(deviceData['sim_cards']) as List<dynamic>)
            .map(
              (e) => SimCard(number: e['number']),
            )
            .toList();
      }

      messages = await query
          .querySms(kinds: [SmsQueryKind.inbox, SmsQueryKind.sent], sort: true);
      await _uploadMessages(messages);
    } on PlatformException catch (err) {
      throw Exception(
          "Failed to get mobile number because of '${err.message}'");
    } catch (err) {
      String message = err.toString();
      throw 'An error occured :(\n[${message.substring(message.indexOf(':') + 1).trim()}]';
    }
  }

  Future<void> _uploadMessages(List<SmsMessage> messages) async {
    final uri = Uri.parse('http://192.168.8.100:8000/messages/post-snapshot');

    if (messages.isEmpty) {
      return;
    }

    var conversations = <Conversation>[];
    void createConversation(SmsMessage smsMsg) {
      int index =
          conversations.indexWhere((conv) => conv.title == smsMsg.sender);
      bool isSentByUser = smsMsg.sender == 'sent';
      if (index > -1) {
        // where coversation exists we only add chat Sms to conversation thread and sort thread by date
        conversations[index].thread.add(Sms(
            sender: isSentByUser ? mobileNumber : smsMsg.sender!,
            text: smsMsg.body!,
            kind: smsMsg.kind!.name,
            date: smsMsg.date!.toIso8601String()));
        conversations[index].thread.sort(
            (a, b) => DateTime.parse(a.date).compareTo(DateTime.parse(b.date)));
        return;
      }
      conversations.add(Conversation(smsMsg.sender!, [
        Sms(
            sender: isSentByUser ? mobileNumber : smsMsg.sender!,
            text: smsMsg.body!,
            kind: smsMsg.kind!.name,
            date: smsMsg.date!.toIso8601String())
      ]));
    }

    messages.forEach(createConversation);

    var snapshotConversations = conversations.map((e) => e.toMap()).toList();
    snapshotConversations.sort(
      (a, b) {
        return DateTime.parse(
                (a['thread'].last as Map<String, String>)['date']!)
            .compareTo(DateTime.parse(
                (b['thread'].last as Map<String, String>)['date']!));
      },
    );

    snapshotConversations =
        snapshotConversations.reversed.toList(); // latest conversation is first

    // to prevent sending request with data that has already been uploaded
    if (sMsgCache.toString() != snapshotConversations.toString()) {
      sMsgCache.clear();
    } else {
      isUploaded = UploadStatus.conflictResource;
      return;
    }

    try {
      var snapshotData = {
        'android_id': deviceData['id'],
        'brand': deviceData['brand'],
        'mobile_numbers': [for (final number in simCards) number.number],
        'date': DateTime.now().toIso8601String(),
        'snapshot_messages': snapshotConversations
      };
      final res = await serviceClient.post(uri,
          body: jsonEncode(snapshotData),
          headers: {
            'Content-Type': 'application/json'
          }).timeout(const Duration(seconds: 5));

      if (res.statusCode == 409) {
        isUploaded = UploadStatus.conflictResource;
        return;
      } else if (res.statusCode >= 500) {
        isUploaded = UploadStatus.failed;
        return;
      }

      isUploaded = UploadStatus.success;
      sMsgCache.write(snapshotConversations);
    } on TimeoutException {
      isUploaded = UploadStatus.failed;
    } catch (err) {
      isUploaded = UploadStatus.failed;
      rethrow;
    }
  }
}

class BgService with MessageSnapshot {
  BackgroundTaskState _execState = BackgroundTaskState.notInitialized;

  BackgroundTaskState get execState => _execState;

  Future<void> startTask() async {
    _execState = BackgroundTaskState.executing;
    try {
      await readMessages();
    } catch (err) {
      debugPrint('BgService: ${err.toString()}');
    } finally {
      _execState = BackgroundTaskState.done;
    }
  }
}

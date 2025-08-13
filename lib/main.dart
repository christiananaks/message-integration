import 'package:flutter/material.dart';

import 'package:flutter_background_service/flutter_background_service.dart';

import './utils/helper.dart';
import 'model/message_snapshot.dart';
import './service/background_service.dart';

enum UploadStatus { notInitialized, success, failed, conflictResource }

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // spawns the background service
  await initializeService();

  runApp(const MyApp());
}

var kColorSheme = ThemeData().copyWith(
    colorScheme:
        ColorScheme.fromSeed(seedColor: const Color.fromARGB(255, 151, 7, 55)));

class MyApp extends StatelessWidget {
  const MyApp([Key? key]) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: kColorSheme,
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with WidgetsBindingObserver, MessageSnapshot {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    serviceClient.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final service = FlutterBackgroundService();

    if (state == AppLifecycleState.paused) {
      service.isRunning().then(
        (value) async {
          if (!value) {
            await service.startService();
            return;
          }
          service.invoke('stopService');
        },
      );
    }

    if (state == AppLifecycleState.resumed) {
      service.isRunning().then(
        (value) {
          if (value) service.invoke('stopService');
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder(
        future: readMessages(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: Colors.pink,
              ),
            );
          }

          if (snapshot.hasError) return errorWidget(snapshot);

          debugPrint(
              'Phone number: $mobileNumber, sim card 1: ${simCards.isNotEmpty ? simCards[0].number : null}');
          return Center(
            child: Card(
                elevation: 9,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                child: Padding(
                  padding: const EdgeInsets.all(11.0),
                  child: SizedBox(
                    height: 200,
                    width: 280,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Text(
                            [
                              UploadStatus.success,
                              UploadStatus.conflictResource
                            ].contains(isUploaded)
                                ? 'Completed'
                                : 'Failed',
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: [
                                  UploadStatus.success,
                                  UploadStatus.conflictResource
                                ].contains(isUploaded)
                                    ? Colors.green
                                    : const Color.fromARGB(255, 146, 25, 16)),
                          ),
                        ),
                        const Divider(
                          thickness: 2.0,
                          color: Colors.pink,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Text(
                            [
                              UploadStatus.success,
                              UploadStatus.conflictResource
                            ].contains(isUploaded)
                                ? 'Message backup succeeded.\nPress Home to close app.'
                                : 'An error occurred. Please try again after some time.',
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w400,
                                color: Color.fromARGB(255, 81, 77, 77)),
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.pink),
                          onPressed: () {
                            setState(() {
                              readMessages();
                            });
                          },
                          child: Text(
                            'Refresh',
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer),
                          ),
                        )
                      ],
                    ),
                  ),
                )),
          );
        },
      ),
    );
  }
}

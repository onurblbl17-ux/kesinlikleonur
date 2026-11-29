import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:webview_flutter/webview_flutter.dart';

final FlutterLocalNotificationsPlugin notifications = FlutterLocalNotificationsPlugin();

const AndroidNotificationDetails _androidDetails = AndroidNotificationDetails(
  'vardiya',
  'Vardiya hatırlatmaları',
  channelDescription: 'Yaklaşan vardiyalar için hatırlatma ve alarmlar',
  importance: Importance.max,
  priority: Priority.high,
  category: AndroidNotificationCategory.alarm,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  try {
    await notifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  } catch (e) {
    debugPrint('Bildirim başlatılamadı: $e');
  }
  runApp(const VardiyamApp());
}

class VardiyamApp extends StatelessWidget {
  const VardiyamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Vardiyam',
      home: HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final WebViewController _controller;
  bool _permissionAsked = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'VardiyamApp',
        onMessageReceived: (JavaScriptMessage message) => _sync(message.message),
      )
      ..loadFlutterAsset('assets/index.html');
  }

  Future<void> _sync(String raw) async {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    // Ana ekran widget'ı
    try {
      await HomeWidget.saveWidgetData<String>('days', jsonEncode(data['days']));
      await HomeWidget.updateWidget(
        qualifiedAndroidName: 'com.kesinlikleonur.vardiyam.ShiftWidget',
      );
    } catch (e) {
      debugPrint('Widget güncellenemedi: $e');
    }

    // Bildirimler
    final android = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final list = (data['notifs'] as List?) ?? const [];
    if (!_permissionAsked && list.isNotEmpty) {
      _permissionAsked = true;
      try {
        await android?.requestNotificationsPermission();
      } catch (_) {}
    }
    try {
      await notifications.cancelAll();
    } catch (_) {}

    const details = NotificationDetails(android: _androidDetails);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in list) {
      final n = item as Map<String, dynamic>;
      final at = (n['at'] as num).toInt();
      if (at <= now) continue;
      final when = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, at);
      final id = (n['id'] as num).toInt();
      final title = n['title'] as String;
      final body = n['body'] as String;
      try {
        await notifications.zonedSchedule(
          id,
          title,
          body,
          when,
          details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
      } catch (_) {
        try {
          await notifications.zonedSchedule(
            id,
            title,
            body,
            when,
            details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        } catch (e) {
          debugPrint('Bildirim kurulamadı: $e');
        }
      }
    }
  }

  Future<void> _onBack() async {
    try {
      final result = await _controller
          .runJavaScriptReturningResult('window.appBack ? window.appBack() : false');
      if (result.toString() == 'true') return;
    } catch (_) {}
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: SafeArea(child: WebViewWidget(controller: _controller)),
      ),
    );
  }
}

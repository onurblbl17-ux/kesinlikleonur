import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'audio_engine.dart';

final FlutterLocalNotificationsPlugin notifications = FlutterLocalNotificationsPlugin();

String? pendingAyah;
void Function(String payload)? onAyahTap;

void _handleTap(String? payload) {
  if (payload == null || payload.isEmpty) return;
  if (onAyahTap != null) {
    onAyahTap!(payload);
  } else {
    pendingAyah = payload;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.kesinlikleonur.kuran.audio',
      androidNotificationChannelName: "Kur'an dinleme",
      androidNotificationOngoing: true,
    );
  } catch (e) {
    debugPrint('Arka plan ses başlatılamadı: $e');
  }
  try {
    await notifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (NotificationResponse r) => _handleTap(r.payload),
    );
    final launch = await notifications.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      pendingAyah = launch!.notificationResponse?.payload;
    }
  } catch (e) {
    debugPrint('Bildirim başlatılamadı: $e');
  }
  runApp(const KuranApp());
  if (const bool.fromEnvironment('VOICE_PROBE')) {
    Future.delayed(const Duration(seconds: 8), _probeVoices);
  }
}

/// Yalnızca test derlemesinde: her Türkçe sesle örnek kayıt üretir (ses perdesi ölçümü için).
Future<void> _probeVoices() async {
  final tts = FlutterTts();
  try {
    await tts.awaitSynthCompletion(true);
    final list = await tts.getVoices;
    for (final v in (list as List)) {
      final m = Map<String, dynamic>.from(v as Map);
      final loc = '${m['locale'] ?? ''}';
      if (!loc.toLowerCase().startsWith('tr')) continue;
      final name = '${m['name']}';
      debugPrint('SESPROBE voice=$name locale=$loc');
      try {
        await tts.setLanguage(loc);
        await tts.setVoice({'name': name, 'locale': loc});
        await tts.setSpeechRate(0.5);
        await tts.setPitch(1.0);
        await tts.synthesizeToFile(
            "Rahmân ve Rahîm olan Allah'ın adıyla. Hamd, âlemlerin Rabbi olan Allah'a mahsustur.",
            'probe_$name.wav');
        await Future.delayed(const Duration(seconds: 6));
        debugPrint('SESPROBE ok=$name');
      } catch (e) {
        debugPrint('SESPROBE fail=$name $e');
      }
    }
  } catch (e) {
    debugPrint('SESPROBE error $e');
  }
  debugPrint('SESPROBE done');
}

class KuranApp extends StatelessWidget {
  const KuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      title: "Kur'an-ı Kerim",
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
  bool _pageReady = false;
  late final AudioEngine _audio = AudioEngine((m) {
    if (_pageReady) {
      _controller.runJavaScript('window.nativeAudio && window.nativeAudio(${jsonEncode(m)})');
    }
  });

  void _openAyah(String payload) {
    final n = int.tryParse(payload);
    if (n == null) return;
    if (!_pageReady) {
      pendingAyah = payload;
      return;
    }
    _controller.runJavaScript('window.openAyah && window.openAyah($n)');
  }

  @override
  void initState() {
    super.initState();
    onAyahTap = _openAyah;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          _pageReady = true;
          final p = pendingAyah;
          pendingAyah = null;
          if (p != null) {
            Future.delayed(const Duration(milliseconds: 400), () => _openAyah(p));
          }
        },
      ))
      ..addJavaScriptChannel(
        'VardiyamApp',
        onMessageReceived: (JavaScriptMessage message) => _onMessage(message.message),
      );
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    _controller.loadFlutterAsset('assets/index.html');
  }

  AndroidNotificationDetails _details(String channel, String body) {
    final ezan = channel == 'ezan';
    return AndroidNotificationDetails(
      ezan ? 'ezan' : 'ayet',
      ezan ? 'Ezan vakitleri' : 'Günün ayeti',
      channelDescription: ezan ? 'Namaz vakti bildirimleri' : 'Her gün bir ayet',
      importance: ezan ? Importance.max : Importance.defaultImportance,
      priority: ezan ? Priority.high : Priority.defaultPriority,
      styleInformation: BigTextStyleInformation(body),
    );
  }

  void _onMessage(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final audio = data['audio'];
      if (audio is Map) {
        _audio.command(Map<String, dynamic>.from(audio));
        return;
      }
      if (data['ttsVoices'] == true) {
        _audio.voices().then((v) {
          _controller.runJavaScript('window.ttsVoices && window.ttsVoices(${jsonEncode(v)})');
        });
        return;
      }
      final test = data['ttsTest'];
      if (test is Map) {
        _audio.test(Map<String, dynamic>.from(test));
        return;
      }
    } catch (_) {
      return;
    }
    _sync(raw);
  }

  Future<void> _sync(String raw) async {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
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

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in list) {
      final n = item as Map<String, dynamic>;
      final at = (n['at'] as num).toInt();
      if (at <= now) continue;
      final when = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, at);
      final id = (n['id'] as num).toInt();
      final title = n['title'] as String;
      final body = n['body'] as String;
      final payload = n['p'] as String?;
      final details = NotificationDetails(android: _details((n['ch'] as String?) ?? 'ayet', body));
      try {
        await notifications.zonedSchedule(
          id,
          title,
          body,
          when,
          details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          payload: payload,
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
            payload: payload,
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
        backgroundColor: const Color(0xFF0F4D3A),
        body: SafeArea(child: WebViewWidget(controller: _controller)),
      ),
    );
  }
}

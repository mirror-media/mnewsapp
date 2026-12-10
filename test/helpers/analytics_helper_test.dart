import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tv/helpers/analyticsHelper.dart';

class _FirebaseAppWithCrashlytics extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    final apps = await super.initializeCore();
    apps.single.pluginConstants['plugins.flutter.io/firebase_crashlytics'] = {
      'isCrashlyticsCollectionEnabled': true,
    };
    return apps;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setUp(_FirebaseAppWithCrashlytics());

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const analytics = BasicMessageChannel<Object?>(
    'dev.flutter.pigeon.firebase_analytics_platform_interface.'
    'FirebaseAnalyticsHostApi.logEvent',
    StandardMessageCodec(),
  );
  const crashlytics = MethodChannel('plugins.flutter.io/firebase_crashlytics');
  late List<Map<Object?, Object?>> analyticsEvents;

  setUpAll(() async {
    await Firebase.initializeApp();
  });

  setUp(() {
    analyticsEvents = [];
    messenger.setMockDecodedMessageHandler(analytics, (message) async {
      final arguments = message as List<Object?>;
      analyticsEvents.add(arguments.single as Map<Object?, Object?>);
      return <Object?>[null];
    });
  });

  tearDown(() {
    messenger.setMockDecodedMessageHandler(analytics, null);
    messenger.setMockMethodCallHandler(crashlytics, null);
  });

  test(
    'mirrors GA screen fields and preserves order during navigation',
    () async {
      final firstWrite = Completer<void>();
      final firstWriteStarted = Completer<void>();
      final keys = <String, String>{};
      messenger.setMockMethodCallHandler(crashlytics, (call) async {
        expect(call.method, 'Crashlytics#setCustomKey');
        final key = call.arguments['key'] as String;
        final value = call.arguments['value'] as String;
        if (value == 'HomePage' && key == 'ga_screen_name') {
          firstWriteStarted.complete();
          await firstWrite.future;
        }
        keys[key] = value;
        return null;
      });

      final home = AnalyticsHelper.sendScreenView(screenName: 'HomePage');
      await firstWriteStarted.future.timeout(const Duration(seconds: 5));
      const name = 'NewsPage categorySlug=politics';
      final news = AnalyticsHelper.sendScreenView(screenName: name);
      await Future<void>.delayed(Duration.zero);
      final valuesBeforeFirstWriteCompleted = keys.values.toList();
      firstWrite.complete();
      await Future.wait([home, news]);

      expect(valuesBeforeFirstWriteCompleted, isNot(contains(name)));
      expect(analyticsEvents, hasLength(2));
      expect(analyticsEvents.last, {
        'eventName': 'screen_view',
        'parameters': {'screen_name': name, 'screen_class': name},
      });
      expect(keys, {'ga_screen_name': name, 'ga_screen_class': name});
    },
  );

  test('keeps GA working when the Crashlytics write fails', () async {
    messenger.setMockMethodCallHandler(crashlytics, (_) async {
      throw PlatformException(code: 'unavailable');
    });

    await AnalyticsHelper.sendScreenView(screenName: 'SearchPage');

    expect(analyticsEvents.single['parameters'], {
      'screen_name': 'SearchPage',
      'screen_class': 'SearchPage',
    });
  });

  test('updates article metadata and clears only the active article', () async {
    final keys = <String, String>{};
    messenger.setMockMethodCallHandler(crashlytics, (call) async {
      expect(call.method, 'Crashlytics#setCustomKey');
      keys[call.arguments['key'] as String] = call.arguments['value'] as String;
      return null;
    });

    final firstPage = Object();
    final nextPage = Object();
    await AnalyticsHelper.setArticleContext(
      firstPage,
      slug: 'first-story',
      title: '第一篇新聞',
      category: '政治',
      format: 'article',
      loadState: 'loaded',
    );
    expect(keys, {
      'article_slug': 'first-story',
      'article_title': '第一篇新聞',
      'article_category': '政治',
      'article_format': 'article',
      'article_load_state': 'loaded',
    });

    // A related-story tap first replaces the slug and clears unloaded fields.
    await AnalyticsHelper.setArticleContext(
      firstPage,
      slug: 'related-story',
      loadState: 'loading',
    );
    expect(keys['article_slug'], 'related-story');
    expect(keys['article_title'], isEmpty);
    expect(keys['article_category'], isEmpty);

    final nextWrite = AnalyticsHelper.setArticleContext(
      nextPage,
      slug: 'next-story',
      loadState: 'loading',
    );
    await AnalyticsHelper.clearArticleContext(firstPage);
    await nextWrite;
    expect(keys['article_slug'], 'next-story');

    await AnalyticsHelper.clearArticleContext(nextPage);
    expect(keys.values, everyElement(isEmpty));
    expect(analyticsEvents, isEmpty);
  });
}

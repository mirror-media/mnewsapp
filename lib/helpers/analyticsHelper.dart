import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:tv/models/category.dart';

class AnalyticsHelper {
  static final FirebaseAnalytics analytics = FirebaseAnalytics.instance;
  static Future<void> _crashKeyWrite = Future<void>.value();
  static Object? _articleOwner;
  static const _emptyArticleKeys = {
    'article_slug': '',
    'article_title': '',
    'article_category': '',
    'article_format': '',
    'article_load_state': '',
  };

  static Future<void> sendScreenView({required String screenName}) async {
    final screenClass = screenName;
    final crashKeyWrite = _writeCrashKeys({
      'ga_screen_name': screenName,
      'ga_screen_class': screenClass,
    });

    await Future.wait([
      analytics.logScreenView(screenName: screenName, screenClass: screenClass),
      crashKeyWrite,
    ]);
  }

  static Future<void> setArticleContext(
    Object owner, {
    required String slug,
    String title = '',
    String category = '',
    String format = '',
    required String loadState,
  }) {
    _articleOwner = owner;
    return _writeCrashKeys({
      'article_slug': slug,
      'article_title': title,
      'article_category': category,
      'article_format': format,
      'article_load_state': loadState,
    });
  }

  static Future<void> clearArticleContext(Object owner) async {
    // A previous route can be disposed after the next one becomes current.
    if (!identical(_articleOwner, owner)) return;
    _articleOwner = null;
    await _writeCrashKeys(_emptyArticleKeys);
  }

  static Future<void> _writeCrashKeys(Map<String, String> keys) {
    _crashKeyWrite = _crashKeyWrite.then((_) async {
      try {
        final crashlytics = FirebaseCrashlytics.instance;
        await Future.wait(
          keys.entries.map(
            (entry) => crashlytics.setCustomKey(entry.key, entry.value),
          ),
        );
      } catch (error) {
        debugPrint(
          'Crashlytics keys could not be updated: ${error.runtimeType}',
        );
      }
    });
    return _crashKeyWrite;
  }

  static logAppOpen() async {
    await analytics.logAppOpen();
  }

  static logSearch({required String searchText}) async {
    await analytics.logSearch(searchTerm: searchText);
  }

  static logStory({
    required String slug,
    required String title,
    required List<Category>? category,
  }) async {
    String categoryName = '';
    if (category != null) {
      for (var item in category) {
        categoryName = categoryName + item.name + ',';
      }
    }
    await analytics.logEvent(name: 'open_story', parameters: {
      'slug': slug,
      'title': title,
      'category': categoryName,
    });
  }

  static logClick({
    required String slug,
    required String title,
    required String location,
  }) async {
    await analytics.logEvent(name: 'click', parameters: {
      'location': location,
      'slug': slug,
      'title': title,
    });
  }

  static logShare({
    required String name,
    required String type,
  }) async {
    await analytics.logShare(contentType: type, itemId: name, method: "");
  }
}

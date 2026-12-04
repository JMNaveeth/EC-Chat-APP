import 'dart:collection';

import '../domain/translation_result.dart';

/// Fixed-capacity in-memory Least-Recently-Used cache for translations.
class LruTranslationCache {
  LruTranslationCache({this.maxEntries = 500})
      : assert(maxEntries > 0, 'maxEntries must be positive');

  final int maxEntries;
  final LinkedHashMap<String, TranslationResult> _entries =
      LinkedHashMap<String, TranslationResult>();

  int get length => _entries.length;

  TranslationResult? get(String key) {
    final hit = _entries.remove(key);
    if (hit == null) return null;
    _entries[key] = hit;
    return hit;
  }

  void put(String key, TranslationResult value) {
    _entries.remove(key);
    if (_entries.length >= maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _entries[key] = value;
  }

  void clear() => _entries.clear();
}

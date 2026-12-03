import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../net/api_client.dart';

/// Minimal paginated loader shared by list screens.
class PagedController<T> extends ChangeNotifier {
  PagedController(this._fetch);
  final Future<Paged<T>> Function(int page) _fetch;

  final items = <T>[];
  int total = 0;
  int _page = 0;
  bool loading = false;
  bool hasMore = true;
  String? error;

  Future<void> refresh() async {
    _page = 0;
    hasMore = true;
    error = null;
    items.clear();
    notifyListeners();
    await more();
  }

  Future<void> more() async {
    if (loading || !hasMore) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final p = await _fetch(_page + 1);
      _page++;
      items.addAll(p.items);
      total = p.total;
      hasMore = p.items.isNotEmpty && p.hasMore;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Call from a ScrollNotification listener.
  bool onScroll(ScrollNotification n) {
    if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) more();
    return false;
  }
}

import 'dart:typed_data';

/// Small in-memory LRU for protected photos. Never written to disk and
/// cleared on logout / server change.
class PhotoCache {
  PhotoCache({this.maxBytes = 24 * 1024 * 1024});
  final int maxBytes;
  final _map = <String, Uint8List>{};
  final _inflight = <String, Future<Uint8List>>{};
  int _size = 0;

  Future<Uint8List> get(String key, Future<List<int>> Function() load) {
    final hit = _map.remove(key);
    if (hit != null) {
      _map[key] = hit;
      return Future.value(hit);
    }
    return _inflight[key] ??= load().then((b) {
      final bytes = Uint8List.fromList(b);
      _put(key, bytes);
      return bytes;
    }).whenComplete(() => _inflight.remove(key));
  }

  void _put(String key, Uint8List v) {
    _map[key] = v;
    _size += v.length;
    while (_size > maxBytes && _map.isNotEmpty) {
      final k = _map.keys.first;
      _size -= _map.remove(k)!.length;
    }
  }

  void evict(String key) {
    final v = _map.remove(key);
    if (v != null) _size -= v.length;
  }

  void clear() {
    _map.clear();
    _inflight.clear();
    _size = 0;
  }
}

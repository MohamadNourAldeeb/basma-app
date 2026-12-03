import 'package:basma/core/security/url_policy.dart';
import 'package:basma/data/format.dart';
import 'package:basma/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('server URL policy', () {
    test('normalizes and keeps LAN http', () {
      final c = checkServerUrl(' http://192.168.1.20:8000/ ');
      expect(c.ok, isTrue);
      expect(c.url, 'http://192.168.1.20:8000');
      expect(c.insecurePublic, isFalse);
    });
    test('adds https and strips /api/v1', () {
      final c = checkServerUrl('basma.example.com/api/v1');
      expect(c.url, 'https://basma.example.com');
    });
    test('flags public http', () {
      expect(checkServerUrl('http://basma.example.com').insecurePublic, isTrue);
      expect(checkServerUrl('http://8.8.8.8').insecurePublic, isTrue);
      expect(checkServerUrl('http://10.0.2.2:8000').insecurePublic, isFalse);
      expect(checkServerUrl('http://localhost:8000').insecurePublic, isFalse);
    });
    test('rejects dangerous input', () {
      expect(checkServerUrl('ftp://x.com').ok, isFalse);
      expect(checkServerUrl('https://user:pw@x.com').ok, isFalse);
      expect(checkServerUrl('https://x.com/?a=1').ok, isFalse);
      expect(checkServerUrl('javascript:alert(1)').ok, isFalse);
      expect(checkServerUrl('').ok, isFalse);
    });
  });

  group('search result parsing', () {
    test('no_match never exposes a person', () {
      final r = SearchResult.fromJson({
        'search_id': 's1',
        'status': 'no_match',
        'similarity': 31.2,
        'threshold': 55,
        'strong_threshold': 80,
        'elapsed_ms': 390,
        'person': {'id': 'p', 'full_name': 'leak'},
        'matched_photo_url': '/api/v1/photos/x',
        'candidates': [
          {'person_id': 'p', 'full_name': 'leak', 'similarity': 30}
        ],
      });
      expect(r.status, MatchStatus.noMatch);
      expect(r.person, isNull);
      expect(r.matchedPhotoUrl, isNull);
      expect(r.candidates, isEmpty);
    });
    test('match parses person', () {
      final r = SearchResult.fromJson({
        'search_id': 's2',
        'status': 'match',
        'similarity': 94.2,
        'elapsed_ms': 420,
        'person': {'id': 'p1', 'full_name': 'سامر يوسف الحداد', 'code': '004-1187', 'group': {'id': 'g', 'name': 'الصيانة'}},
        'candidates': [],
      });
      expect(r.person!.group!.name, 'الصيانة');
      expect(r.similarity.round(), 94);
    });
  });

  test('formatting', () {
    expect(formatSeconds(420), '0.42');
    expect(formatBirth('1989-03-14'), '14 / 03 / 1989');
    expect(countPhrase(3), '3 عمليات');
    expect(countPhrase(2), 'عمليتان');
    expect(formatTime(DateTime(2026, 12, 2, 14, 58)), '2:58 م');
  });
}

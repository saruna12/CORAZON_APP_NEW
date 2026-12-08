import 'package:flutter_test/flutter_test.dart';

import 'package:corazon_clean/modul_search.dart';

void main() {
  group('module search', () {
    const modul = {
      'judul': 'Anatomi Jantung',
      'deskripsi': 'Materi sistem kardiovaskular',
    };

    test('matches title and description without case sensitivity', () {
      expect(matchesModulSearchQuery(modul, 'JANTUNG'), isTrue);
      expect(matchesModulSearchQuery(modul, 'kardiovaskular'), isTrue);
    });

    test('trims query and accepts an empty query', () {
      expect(matchesModulSearchQuery(modul, '  anatomi  '), isTrue);
      expect(matchesModulSearchQuery(modul, '   '), isTrue);
    });

    test('searches links in both the current and legacy fields', () {
      expect(
        matchesModulSearchQuery(
          {'judul': 'Slide', 'link_materi': 'https://docs.google.com/slides'},
          'google.com',
        ),
        isTrue,
      );
      expect(
        matchesModulSearchQuery(
          {'judul': 'Video', 'link': 'https://example.com/video'},
          'example.com',
        ),
        isTrue,
      );
    });

    test('rejects a query absent from title and description', () {
      expect(matchesModulSearchQuery(modul, 'fisiologi'), isFalse);
    });
  });
}

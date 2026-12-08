import 'package:flutter_test/flutter_test.dart';

import 'package:corazon_clean/modul_access.dart';

void main() {
  group('module management access', () {
    test('allows active lecturers and laboratory assistants', () {
      expect(canManageModul('dosen'), isTrue);
      expect(canManageModul('aslab'), isTrue);
    });

    test('does not use the interface label as an internal role', () {
      expect(canManageModul('Pengelola Laboratorium'), isFalse);
    });

    test('denies students and inactive managers', () {
      expect(canManageModul('mahasiswa'), isFalse);
      expect(canManageModul('dosen', isActive: false), isFalse);
      expect(canManageModul('aslab', isActive: false), isFalse);
    });
  });
}

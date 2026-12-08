import 'package:flutter_test/flutter_test.dart';

import 'package:corazon_clean/active_class_access.dart';

void main() {
  const activeSettings = {
    'class_id': 'period-2',
    'active_code': 'LAB-2',
    'active': true,
  };

  test('restoring Aslab to student preserves access in the same class', () {
    final profile = {
      'role': 'mahasiswa',
      'class_id': 'period-2',
      'class_code': 'LAB-2',
      'is_aktif': true,
    };

    expect(isActiveClassMember(profile, activeSettings), isTrue);
  });

  test('does not auto-accept a profile with a mismatched class identity', () {
    final profile = {
      'role': 'mahasiswa',
      'class_id': 'period-1',
      'class_code': 'LAB-2',
      'is_aktif': true,
    };

    expect(isActiveClassMember(profile, activeSettings), isFalse);
  });

  test('denies inactive users and closed periods', () {
    final profile = {
      'role': 'aslab',
      'class_id': 'period-2',
      'class_code': 'LAB-2',
      'is_aktif': false,
    };

    expect(isActiveClassMember(profile, activeSettings), isFalse);
    expect(
      isActiveClassMember(profile, {...activeSettings, 'active': false}),
      isFalse,
    );
  });

  test('allows a lecturer without a member class identity', () {
    expect(
      hasActiveDashboardAccess({'role': 'dosen'}, activeSettings),
      isTrue,
    );
  });
}

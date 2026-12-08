import 'package:corazon_clean/class_reactivation_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const activeClassId = 'period-2';
  const activeClassCode = 'LAB-2';

  test('an authenticated account without a profile can join as a student', () {
    expect(
      planStudentReactivation(
        existingProfile: null,
        newClassId: activeClassId,
        newClassCode: activeClassCode,
      ),
      StudentReactivationPlan.createProfile,
    );
  });

  test(
      'old student and Aslab profiles join a new period without carrying scores',
      () {
    for (final role in ['mahasiswa', 'aslab']) {
      expect(
        planStudentReactivation(
          existingProfile: {
            'class_id': 'period-1',
            'class_code': 'LAB-1',
            'role': role,
            'is_aktif': true,
          },
          newClassId: activeClassId,
          newClassCode: activeClassCode,
        ),
        StudentReactivationPlan.startNewClassPeriod,
      );
    }
  });

  test('same-class role downgrade preserves membership period', () {
    expect(
      planStudentReactivation(
        existingProfile: {
          'class_id': activeClassId,
          'class_code': activeClassCode,
          'role': 'aslab',
          'is_aktif': true,
        },
        newClassId: activeClassId,
        newClassCode: activeClassCode,
      ),
      StudentReactivationPlan.downgradeAslabToStudent,
    );
  });

  test('does not self-reactivate inactive accounts or mismatched class codes',
      () {
    expect(
      planStudentReactivation(
        existingProfile: {
          'class_id': activeClassId,
          'class_code': activeClassCode,
          'role': 'aslab',
          'is_aktif': false,
        },
        newClassId: activeClassId,
        newClassCode: activeClassCode,
      ),
      StudentReactivationPlan.reject,
    );
    expect(
      planStudentReactivation(
        existingProfile: {
          'class_id': activeClassId,
          'class_code': 'OTHER',
          'role': 'mahasiswa',
        },
        newClassId: activeClassId,
        newClassCode: activeClassCode,
      ),
      StudentReactivationPlan.reject,
    );
  });
}

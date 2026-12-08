enum StudentReactivationPlan {
  createProfile,
  startNewClassPeriod,
  downgradeAslabToStudent,
  alreadyActive,
  reject,
}

StudentReactivationPlan planStudentReactivation({
  required Map<String, dynamic>? existingProfile,
  required String newClassId,
  required String newClassCode,
}) {
  if (existingProfile == null) {
    return StudentReactivationPlan.createProfile;
  }

  final oldClassId = existingProfile['class_id']?.toString().trim() ?? '';
  final oldClassCode = existingProfile['class_code']?.toString().trim() ?? '';
  final role = existingProfile['role']?.toString().toLowerCase() ?? '';
  final isActive = existingProfile['is_aktif'] != false;

  if (oldClassId.isEmpty ||
      oldClassCode.isEmpty ||
      (role != 'mahasiswa' && role != 'aslab')) {
    return StudentReactivationPlan.reject;
  }
  if (oldClassId != newClassId) {
    return StudentReactivationPlan.startNewClassPeriod;
  }
  if (oldClassCode.trim().toLowerCase() != newClassCode.trim().toLowerCase()) {
    return StudentReactivationPlan.reject;
  }
  if (role == 'mahasiswa' && isActive) {
    return StudentReactivationPlan.alreadyActive;
  }
  if (role == 'aslab' && isActive) {
    return StudentReactivationPlan.downgradeAslabToStudent;
  }
  return StudentReactivationPlan.reject;
}

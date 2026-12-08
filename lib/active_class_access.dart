bool isActiveClassMember(
  Map<String, dynamic> profile,
  Map<String, dynamic>? classSettings, {
  Set<String> allowedRoles = const {'mahasiswa', 'aslab'},
}) {
  if (classSettings == null || classSettings['active'] == false) return false;

  final role = profile['role']?.toString().toLowerCase();
  final activeClassId = classSettings['class_id']?.toString().trim() ?? '';
  final activeClassCode =
      classSettings['active_code']?.toString().trim() ?? '';
  return allowedRoles.contains(role) &&
      profile['is_aktif'] != false &&
      activeClassId.isNotEmpty &&
      activeClassCode.isNotEmpty &&
      profile['class_id']?.toString().trim() == activeClassId &&
      profile['class_code']?.toString().trim() == activeClassCode;
}

bool hasActiveDashboardAccess(
  Map<String, dynamic> profile,
  Map<String, dynamic>? classSettings,
) {
  if (classSettings == null || classSettings['active'] == false) return false;
  if (profile['is_aktif'] == false) return false;

  final role = profile['role']?.toString().toLowerCase();
  if (role == 'dosen') return true;
  return isActiveClassMember(profile, classSettings);
}

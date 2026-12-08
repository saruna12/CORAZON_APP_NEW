bool canManageModul(String? role, {bool isActive = true}) {
  return isActive && (role == 'dosen' || role == 'aslab');
}

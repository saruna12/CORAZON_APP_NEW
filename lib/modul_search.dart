bool matchesModulSearchQuery(Map<String, dynamic> modul, String query) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) return true;

  final searchableFields = [
    modul['judul'],
    modul['link_materi'],
    modul['link'],
    modul['deskripsi'],
  ].whereType<Object>().map((value) => value.toString());
  return searchableFields.join(' ').toLowerCase().contains(normalizedQuery);
}

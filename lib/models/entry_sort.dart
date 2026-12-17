import 'vault.dart';

enum EntrySortOrder { ascending, descending }

/// Sort display indices so actions still address the original vault entries.
List<int> sortedEntryIndices(
  List<VaultEntry> entries, {
  String query = '',
  EntrySortOrder order = EntrySortOrder.ascending,
}) {
  final search = query.toLowerCase();
  final indices = [
    for (var i = 0; i < entries.length; i++)
      if ([
        entries[i].title,
        entries[i].username,
        entries[i].url,
      ].any((value) => value.toLowerCase().contains(search)))
        i,
  ];
  indices.sort((a, b) {
    final comparison = entries[a].title.toLowerCase().compareTo(
      entries[b].title.toLowerCase(),
    );
    // Preserve insertion order for names that differ only by letter case.
    if (comparison == 0) return a.compareTo(b);
    return order == EntrySortOrder.ascending ? comparison : -comparison;
  });
  return indices;
}

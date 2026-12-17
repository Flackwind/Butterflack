import 'package:butterflack/models/entry_sort.dart';
import 'package:butterflack/models/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<VaultEntry> entries;

  setUp(() {
    entries = [
      VaultEntry(title: 'Zulu', username: 'work', password: 'zulu-password'),
      VaultEntry(title: 'alpha', url: 'https://work.example'),
      VaultEntry(title: 'Beta', username: 'personal'),
      VaultEntry(title: 'Alpha', username: 'work'),
    ];
  });

  test('ascending ignores case and keeps equal titles in insertion order', () {
    expect(sortedEntryIndices(entries), [1, 3, 2, 0]);
    expect(entries.map((entry) => entry.title), [
      'Zulu',
      'alpha',
      'Beta',
      'Alpha',
    ]);
  });

  test('descending preserves original indices for credential actions', () {
    final indices = sortedEntryIndices(
      entries,
      order: EntrySortOrder.descending,
    );
    expect(indices, [0, 2, 1, 3]);
    expect(entries[indices.first].password, 'zulu-password');
    entries[indices[1]].title = 'Edited Beta';
    expect(entries[2].title, 'Edited Beta');
    entries.removeAt(indices.first);
    expect(entries.map((entry) => entry.title), [
      'alpha',
      'Edited Beta',
      'Alpha',
    ]);
  });

  test('search by title, username or URL retains the selected order', () {
    expect(sortedEntryIndices(entries, query: 'WORK'), [1, 3, 0]);
    expect(
      sortedEntryIndices(
        entries,
        query: 'WORK',
        order: EntrySortOrder.descending,
      ),
      [0, 1, 3],
    );
    expect(sortedEntryIndices(entries, query: 'alpha'), [1, 3]);
    expect(sortedEntryIndices(entries, query: 'missing'), isEmpty);
    expect(sortedEntryIndices([]), isEmpty);
  });
}

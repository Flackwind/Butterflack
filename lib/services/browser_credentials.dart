import '../models/vault.dart';

/// Protocol recovered from chrome_extension/*.js and the Dart snapshot.
/// IDs identify entries only for the lifetime of the unlocked vault.
class BrowserCredentials {
  static String? host(String value) {
    final parsed = Uri.tryParse(
      value.contains('://') ? value : 'https://$value',
    );
    if (parsed == null ||
        !['http', 'https'].contains(parsed.scheme) ||
        parsed.host.isEmpty) {
      return null;
    }
    return parsed.host.toLowerCase();
  }

  static List<Map<String, String>> candidates(Vault vault, String origin) {
    final requested = host(origin);
    if (requested == null) return [];
    return [
      for (var gi = 0; gi < vault.groups.length; gi++)
        for (var ei = 0; ei < vault.groups[gi].entries.length; ei++)
          if (host(vault.groups[gi].entries[ei].url) == requested)
            {
              'id': '$gi:$ei',
              'title': vault.groups[gi].entries[ei].title,
              'username': vault.groups[gi].entries[ei].username,
            },
    ];
  }

  static VaultEntry? credential(Vault vault, String id) {
    final parts = id.split(':');
    if (parts.length != 2) return null;
    final gi = int.tryParse(parts[0]);
    final ei = int.tryParse(parts[1]);
    if (gi == null ||
        ei == null ||
        gi < 0 ||
        gi >= vault.groups.length ||
        ei < 0 ||
        ei >= vault.groups[gi].entries.length) {
      return null;
    }
    return vault.groups[gi].entries[ei];
  }
}

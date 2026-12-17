// Reconstructed from package:butterflack/models/vault.dart in libapp.so.
class Vault {
  Vault({required this.groups});
  factory Vault.empty() => Vault(groups: [VaultGroup(name: 'Generale')]);
  factory Vault.fromJson(Map<String, dynamic> json) => Vault(
    groups: (json['groups'] as List? ?? [])
        .map((g) => VaultGroup.fromJson(Map<String, dynamic>.from(g as Map)))
        .toList(),
  );
  final List<VaultGroup> groups;
  Map<String, dynamic> toJson() => {
    'version': 1,
    'groups': groups.map((g) => g.toJson()).toList(),
  };
}

class VaultGroup {
  VaultGroup({required this.name, List<VaultEntry>? entries})
    : entries = entries ?? [];
  factory VaultGroup.fromJson(Map<String, dynamic> json) => VaultGroup(
    name: json['name'] as String? ?? 'Generale',
    entries: (json['entries'] as List? ?? [])
        .map((e) => VaultEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
  String name;
  final List<VaultEntry> entries;
  Map<String, dynamic> toJson() => {
    'name': name,
    'entries': entries.map((e) => e.toJson()).toList(),
  };
}

class VaultEntry {
  VaultEntry({
    required this.title,
    this.username = '',
    this.password = '',
    this.url = '',
    Map<String, String>? customFields,
  }) : customFields = customFields ?? {};
  factory VaultEntry.fromJson(Map<String, dynamic> json) => VaultEntry(
    title: json['title'] as String? ?? 'Senza titolo',
    username: json['username'] as String? ?? '',
    password: json['password'] as String? ?? '',
    url: json['url'] as String? ?? '',
    customFields: Map<String, String>.from(json['customFields'] as Map? ?? {}),
  );
  String title;
  String username;
  String password;
  String url;
  final Map<String, String> customFields;
  Map<String, dynamic> toJson() => {
    'title': title,
    'username': username,
    'password': password,
    'url': url,
    'customFields': customFields,
  };
}

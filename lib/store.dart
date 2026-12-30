import 'dart:convert';

/// Lower case, without spaces and punctuation. '+' is kept: A1 and A1+ differ.
String normalize(String s) => s.toLowerCase().replaceAll('plus', '+').replaceAll(RegExp(r'[^a-z0-9+]'), '');

const aliases = {
  'rm': 'Redmi', 'mi': 'Xiaomi', 'xmi': 'Xiaomi', 'rme': 'Realme', 'sa': 'Samsung', 'vi': 'Vivo',
  'op': 'Oppo', 'opp': 'Oppo', '1+': 'OnePlus', 'inf': 'Infinix', 'tec': 'Tecno', 'mot': 'Motorola',
};

/// Turns a leading short brand name into the full one: "RM A1" -> "Redmi A1".
String expand(String text) {
  final words = text.trim().split(RegExp(r'\s+'));
  words[0] = aliases[normalize(words[0])] ?? words[0];
  return words.join(' ');
}

class Group {
  Group(this.type, this.models);
  final String type;
  final List<List<String>> models;

  Set<String> get brands => {for (final m in models) m[0]};
  bool has(String brand, String name) =>
      models.any((m) => normalize(m[0]) == normalize(brand) && normalize(m[1]) == normalize(name));
  bool add(String brand, String name) {
    if (has(brand, name)) return false;
    models.add([brand, name]);
    return true;
  }
}

/// File format: [{"type": "flat", "brands": {"Vivo": "Y20,Y21"}}]
List<Group> decode(String text) => [
      for (final g in jsonDecode(text) as List)
        (g['brands'] as Map<String, dynamic>).entries.fold(Group(g['type'] as String, []), (group, e) {
          for (final n in (e.value as String).split(',')) {
            if (n.trim().isNotEmpty) group.add(e.key, n.trim());
          }
          return group;
        })
    ];

String encode(List<Group> groups) => jsonEncode([
      for (final g in groups)
        {
          'type': g.type,
          'brands': {for (final b in g.brands) b: g.models.where((m) => m[0] == b).map((m) => m[1].replaceAll(',', ' ')).join(',')}
        }
    ]);

String canonicalBrand(List<Group> groups, String brand) {
  brand = expand(brand);
  for (final g in groups) {
    for (final b in g.brands) {
      if (normalize(b) == normalize(brand)) return b;
    }
  }
  return brand;
}

bool matches(List<String> m, String query) {
  final q = normalize(expand(query));
  return q.isNotEmpty && (normalize(m[1]) == q || normalize('${m[0]}${m[1]}') == q);
}

/// Other model names containing the query, shortest first.
List<String> suggest(List<Group> groups, String query) {
  final q = normalize(expand(query));
  if (q.length < 2) return [];
  final names = {
    for (final g in groups)
      for (final m in g.models)
        if (!matches(m, query) && normalize('${m[0]}${m[1]}').contains(q)) '${m[0]} ${m[1]}'
  }.toList()
    ..sort((a, b) => a.length != b.length ? a.length - b.length : a.compareTo(b));
  return names.take(24).toList();
}

/// Only groups that contain exactly the searched model.
List<Group> find(List<Group> groups, String query) {
  final q = normalize(expand(query));
  if (q.isEmpty) return [];
  return groups.where((g) => g.models.any((m) => matches(m, query))).toList();
}

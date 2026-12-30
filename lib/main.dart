import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'store.dart';

const titles = {'flat': 'Glass Flat', 'curved': 'Glass Curved', 'cover': 'Cover'};
final changes = ValueNotifier<int>(0);
List<Group> groups = [];
late File file;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  file = File('${(await getApplicationDocumentsDirectory()).path}/groups.json');
  try {
    groups = decode(await file.readAsString());
  } catch (_) {
    groups = decode(await rootBundle.loadString('assets/data.json'));
  }
  runApp(MaterialApp(
    title: 'Cover Stock',
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: const Home(),
  ));
}

ThemeData appTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0E7490), brightness: brightness);
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: const AppBarTheme(centerTitle: true, scrolledUnderElevation: 0),
    cardTheme: CardThemeData(elevation: 0, color: scheme.surfaceContainerHigh, shape: round, clipBehavior: Clip.antiAlias, margin: const EdgeInsets.all(6)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
    ),
  );
}

int countModels(bool Function(Group) test) =>
    {for (final g in groups.where(test)) for (final m in g.models) normalize('${m[0]} ${m[1]}')}.length;

void save() {
  groups.removeWhere((g) => g.models.isEmpty);
  File('${file.path}.tmp')
    ..writeAsStringSync(encode(groups), flush: true)
    ..renameSync(file.path);
  changes.value++;
}

Future<bool> confirm(BuildContext context, String question) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(title: Text(question), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Na')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ha')),
      ]),
    ) ==
    true;

void open(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void say(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
Widget live(Widget Function(BuildContext) build) =>
    ValueListenableBuilder<int>(valueListenable: changes, builder: (c, _, __) => build(c));

Future<void> addModel(BuildContext context, String type, [Group? group]) async {
  final brand = TextEditingController();
  final name = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(group == null ? 'New group: ${titles[type]}' : 'Add model'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: brand, decoration: const InputDecoration(labelText: 'Brand (Vivo / VI)')),
        const SizedBox(height: 12),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Model (Y20, Y21, Y22)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
      ],
    ),
  );
  final b = brand.text.trim(), n = name.text.trim();
  if (ok != true || b.isEmpty || n.isEmpty) return;
  final g = group ?? Group(type, []);
  final full = canonicalBrand(groups, b);
  var added = 0, skipped = 0;
  for (final one in n.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
    g.add(full, one) ? added++ : skipped++;
  }
  if (context.mounted) say(context, '$added ta add holo${skipped > 0 ? ', $skipped ta agei chilo' : ''}');
  if (added == 0) return;
  if (!groups.contains(g)) groups.add(g);
  save();
  if (group == null && context.mounted) open(context, GroupPage(g));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final search = TextEditingController();
  String filter = '';

  Future<void> menu(String v) async {
    if (v == 'backup') {
      await Clipboard.setData(ClipboardData(text: encode(groups)));
      if (mounted) say(context, 'Backup copy hoyeche. Kothao paste kore rakhun.');
      return;
    }
    try {
      final data = await Clipboard.getData('text/plain');
      final restored = decode(data!.text!);
      if (restored.isEmpty) throw const FormatException();
      if (!mounted || !await confirm(context, 'Ekhonkar data bodle backup boshabo?')) return;
      groups = restored;
      save();
      if (mounted) say(context, 'Restore hoyeche');
    } catch (_) {
      if (mounted) say(context, 'Clipboard-e thik backup nei');
    }
  }

  Widget big(String text, IconData icon, int count, List<Color> colors, Widget page) => Card(
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: InkWell(
            onTap: () => open(context, page),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
              child: Row(children: [
                Icon(icon, size: 48, color: Colors.white),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(text, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
                    Text('$count model', style: const TextStyle(color: Colors.white)),
                  ]),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => live((context) {
        final q = search.text;
        final scope = filter.isEmpty ? groups : groups.where((g) => g.type == filter).toList();
        final found = find(scope, q);
        final others = suggest(scope, q);
        return Scaffold(
          appBar: AppBar(title: const Text('Cover Stock'), actions: [
            PopupMenuButton<String>(
              onSelected: menu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'backup', child: Text('Backup (copy)')),
                PopupMenuItem(value: 'restore', child: Text('Restore (paste)')),
              ],
            ),
          ]),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            TextField(
              controller: search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Model search korun (Y20, C55...)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(search.clear)),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
              for (final e in {'': 'Sob', ...titles}.entries)
                ChoiceChip(label: Text(e.value), selected: filter == e.key, onSelected: (_) => setState(() => filter = e.key)),
            ]),
            const SizedBox(height: 12),
            if (normalize(q).isEmpty) ...[
              big('GLASS', Icons.smartphone, countModels((g) => g.type != 'cover'), const [Color(0xFF0E7490), Color(0xFF2563EB)], const GlassPage()),
              big('COVER', Icons.phone_android, countModels((g) => g.type == 'cover'), const [Color(0xFF7C3AED), Color(0xFFDB2777)], const BrandPage('cover')),
            ] else ...[
              if (others.isNotEmpty) ...[
                Text(found.isEmpty ? 'Kon model? Chapun:' : 'Kachakachi nam:'),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final name in others) ActionChip(label: Text(name), onPressed: () => setState(() => search.text = name)),
                ]),
                const SizedBox(height: 8),
              ],
              if (found.isEmpty && others.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(normalize(q).length < 2 ? 'Aro ektu likhun' : 'Kono match pawa jayni'),
                ),
              for (final g in found) GroupCard(g, q),
            ],
          ]),
        );
      });
}

class GroupCard extends StatelessWidget {
  const GroupCard(this.group, this.query, {super.key});
  final Group group;
  final String query;

  int _rank(String brand) => group.models.any((m) => m[0] == brand && matches(m, query)) ? 0 : 1;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: () => open(context, GroupPage(group)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${titles[group.type]}  (${group.models.length} model)', style: Theme.of(context).textTheme.titleLarge),
              for (final brand in group.brands.toList()
                ..sort((a, b) => _rank(a) - _rank(b))) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Text(brand, style: TextStyle(fontWeight: FontWeight.bold, color: brandColor(context, brand))),
                ),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in group.models.where((m) => m[0] == brand).toList()
                    ..sort((a, b) => (matches(a, query) ? 0 : 1) - (matches(b, query) ? 0 : 1)))
                    Chip(
                      label: Text(m[1]),
                      backgroundColor: matches(m, query) ? Theme.of(context).colorScheme.primaryContainer : null,
                    ),
                ]),
              ],
            ]),
          ),
        ),
      );
}

Color brandColor(BuildContext context, String brand) {
  final hue = (brand.codeUnits.fold<int>(0, (a, b) => a * 31 + b) % 360).toDouble();
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromAHSL(1, hue, 0.65, dark ? 0.72 : 0.33).toColor();
}

class GlassPage extends StatelessWidget {
  const GlassPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Glass')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          for (final type in ['flat', 'curved'])
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(24),
                title: Text(titles[type]!, style: const TextStyle(fontSize: 22)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(context, BrandPage(type)),
              ),
            ),
        ]),
      );
}

class BrandPage extends StatelessWidget {
  const BrandPage(this.type, {super.key});
  final String type;
  @override
  Widget build(BuildContext context) => live((context) {
        final brands = {for (final g in groups.where((g) => g.type == type)) ...g.brands}.toList()..sort();
        return Scaffold(
          appBar: AppBar(title: Text(titles[type]!)),
          floatingActionButton: FloatingActionButton.extended(
              onPressed: () => addModel(context, type), icon: const Icon(Icons.add), label: const Text('New group')),
          body: brands.isEmpty
              ? const Center(child: Text('Ekhono kono data nei'))
              : GridView.count(crossAxisCount: 2, childAspectRatio: 1.7, padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
                  for (final b in brands)
                    Card(
                      child: InkWell(
                        onTap: () => open(context, ModelPage(type, b)),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(b, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: brandColor(context, b))),
                          Text('${countModels((g) => g.type == type) == 0 ? 0 : {for (final g in groups.where((g) => g.type == type)) for (final m in g.models) if (m[0] == b) m[1]}.length} model'),
                        ]),
                      ),
                    ),
                ]),
        );
      });
}

class ModelPage extends StatelessWidget {
  const ModelPage(this.type, this.brand, {super.key});
  final String type, brand;
  @override
  Widget build(BuildContext context) => live((context) {
        final names = {
          for (final g in groups.where((g) => g.type == type))
            for (final m in g.models)
              if (m[0] == brand) m[1]
        }.toList()
          ..sort();
        return Scaffold(
          appBar: AppBar(title: Text('$brand - ${titles[type]}')),
          body: ListView(children: [
            for (final n in names)
              ListTile(title: Text(n), trailing: const Icon(Icons.chevron_right), onTap: () => open(context, MatchPage(type, brand, n))),
          ]),
        );
      });
}

class MatchPage extends StatelessWidget {
  const MatchPage(this.type, this.brand, this.name, {super.key});
  final String type, brand, name;
  @override
  Widget build(BuildContext context) => live((context) => Scaffold(
        appBar: AppBar(title: Text('$brand $name')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          for (final g in groups.where((g) => g.type == type && g.has(brand, name))) GroupCard(g, '$brand $name'),
        ]),
      ));
}

class GroupPage extends StatelessWidget {
  const GroupPage(this.group, {super.key});
  final Group group;

  @override
  Widget build(BuildContext context) => live((context) => Scaffold(
        appBar: AppBar(title: Text('Edit: ${titles[group.type]}'), actions: [
          IconButton(
            icon: const Icon(Icons.delete_forever),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(title: const Text('Puro group muchben?'), actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Na')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ha')),
                ]),
              );
              if (ok != true || !context.mounted) return;
              Navigator.pop(context);
              groups.remove(group);
              save();
            },
          ),
        ]),
        floatingActionButton: FloatingActionButton(onPressed: () => addModel(context, group.type, group), child: const Icon(Icons.add)),
        body: ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          for (final m in group.models)
            ListTile(
              title: Text('${m[0]} ${m[1]}'),
              trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () async {
                  if (!await confirm(context, '${m[0]} ${m[1]} muchben?')) return;
                  group.models.remove(m);
                  save();
                },
              ),
            ),
        ]),
      ));
}

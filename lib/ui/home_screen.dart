import 'package:flutter/material.dart';

import '../domain/harvest_check.dart';
import 'app_scope.dart';
import 'common.dart';
import 'pond_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PondScope.of(context);
    final book = store.book;
    final today = store.today();
    return Scaffold(
      appBar: AppBar(
        title: Text(book.farmName.isEmpty ? 'Pond log' : book.farmName),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: store.damagedData != null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => addPond(context),
              icon: const Icon(Icons.add),
              label: const Text('Add pond'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          StorageBanners(
            damaged: store.damagedData != null,
            saveError: store.saveError,
            persistent: store.isPersistent,
          ),
          if (book.ponds.isEmpty && store.damagedData == null)
            const Notice(
              tone: Tone.info,
              title: 'No ponds yet',
              lines: [
                'Add a pond, then start a crop in it. Feed, water readings, '
                    'inputs and medicines are logged per crop.',
              ],
            ),
          for (final pond in book.ponds)
            Builder(
              builder: (context) {
                final crops = book.cropsOf(pond.id);
                final current = crops.isEmpty ? null : crops.first;
                final check = current == null
                    ? null
                    : HarvestCheck.of(current, book, today);
                final s = Theme.of(context).colorScheme;
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => PondScreen(pondId: pond.id),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pond.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (pond.registration.isNotEmpty)
                            Text('Reg. ${pond.registration}'),
                          const SizedBox(height: 6),
                          Text(
                            current == null
                                ? 'No crop started'
                                : 'Latest crop: ${current.name} · ${current.species}',
                          ),
                          if (check != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  toneOf(check).icon,
                                  color: toneOf(check) == Tone.bad
                                      ? s.error
                                      : s.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(check.headline)),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

Future<void> addPond(BuildContext context) async {
  final store = PondScope.of(context);
  final name = await askText(
    context,
    title: 'New pond',
    label: 'Pond name',
    hint: 'e.g. Pond 3 (north)',
    action: 'Add',
  );
  if (name == null || !context.mounted) return;
  final err = await store.addPond(name);
  if (err != null && context.mounted) showMessage(context, err);
}

import 'package:flutter/material.dart';

import '../domain/export.dart';
import '../domain/harvest_check.dart';
import '../domain/model.dart';
import 'app_scope.dart';
import 'common.dart';
import 'crop_screen.dart';
import 'theme.dart';

class PondScreen extends StatelessWidget {
  const PondScreen({required this.pondId, super.key});

  final String pondId;

  @override
  Widget build(BuildContext context) {
    final store = PondScope.of(context);
    final book = store.book;
    final pond = book.pondById(pondId);
    if (pond == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This pond is no longer in the log.')),
      );
    }
    final crops = book.cropsOf(pond.id);
    final today = store.today();
    return Scaffold(
      appBar: AppBar(
        title: Text(pond.name),
        actions: [
          IconButton(
            tooltip: 'Edit pond details',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _edit(context, pond),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          StorageBanners(
            damaged: store.damagedData != null,
            saveError: store.saveError,
            persistent: store.isPersistent,
          ),
          Text(
            'Registration: ${pond.registration.isEmpty ? 'not entered' : pond.registration}',
          ),
          if (pond.area.isNotEmpty) Text('Area: ${pond.area}'),
          const SizedBox(height: 4),
          Text(
            'CAA (India) or BFAR (Philippines) number as on your own '
            'certificate. This app does not check it.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Crops',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              FilledButton.icon(
                onPressed: store.damagedData != null
                    ? null
                    : () => _addCrop(context, pond.id),
                icon: const Icon(Icons.add),
                label: const Text('Start crop'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (crops.isEmpty)
            const Notice(tone: Tone.info, title: 'No crops in this pond yet'),
          for (final c in crops)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text('${c.name} · ${c.species}'),
                subtitle: Text(
                  'Stocked ${c.stockingDate} · '
                  '${HarvestCheck.of(c, book, today).headline}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CropScreen(cropId: c.id),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Input and residue history',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          const Text(
            'Every crop, every entry — corrected and struck-out ones '
            'included and marked. It is this app\'s own layout, not a form '
            'prescribed by CAA, BFAR or a processor.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => shareText(
                  context,
                  exportPondHistory(store.book, pond, store.today()),
                  'Input and residue history — ${pond.name}',
                ),
                icon: const Icon(Icons.ios_share),
                label: const Text('Share history'),
              ),
              OutlinedButton(
                onPressed: () => shareText(
                  context,
                  exportPondCsv(store.book, pond),
                  'Pond log CSV — ${pond.name}',
                ),
                child: const Text('Share CSV'),
              ),
              OutlinedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => HistoryPreview(pondId: pond.id),
                  ),
                ),
                child: const Text('Preview'),
              ),
            ],
          ),
          if (crops.isEmpty) ...[
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: () async {
                final ok = await confirm(
                  context,
                  'Remove ${pond.name}?',
                  'It has no crops, so nothing is lost.',
                  'Remove',
                );
                if (!ok || !context.mounted) return;
                final err = await store.deletePond(pond.id);
                if (!context.mounted) return;
                if (err != null) {
                  showMessage(context, err);
                } else {
                  Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove this empty pond'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, Pond pond) async {
    final store = PondScope.of(context);
    final name = TextEditingController(text: pond.name);
    final reg = TextEditingController(text: pond.registration);
    final area = TextEditingController(text: pond.area);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pond details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Pond name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reg,
                decoration: const InputDecoration(
                  labelText: 'Registration number (CAA / BFAR)',
                  hintText: 'as printed on your certificate',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: area,
                decoration: const InputDecoration(
                  labelText: 'Area (optional)',
                  hintText: 'e.g. 0.8 ha',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final err = await store.updatePond(
      pond.copyWith(name: name.text, registration: reg.text, area: area.text),
    );
    if (err != null && context.mounted) showMessage(context, err);
  }

  Future<void> _addCrop(BuildContext context, String pondId) async {
    final store = PondScope.of(context);
    final name = TextEditingController();
    final species = TextEditingController();
    final stocked = TextEditingController(text: store.today());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start a crop'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Crop name',
                  hintText: 'e.g. Crop 1, 2027',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: species,
                decoration: const InputDecoration(
                  labelText: 'Species stocked',
                  hintText: 'e.g. Penaeus vannamei',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: stocked,
                decoration: const InputDecoration(
                  labelText: 'Stocking date (yyyy-mm-dd)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Start'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final err = await store.addCrop(
      pondId: pondId,
      name: name.text,
      species: species.text,
      stockingDate: stocked.text.trim(),
    );
    if (err != null && context.mounted) showMessage(context, err);
  }
}

/// The text history exactly as it will be shared, to read before sending.
class HistoryPreview extends StatelessWidget {
  const HistoryPreview({required this.pondId, super.key});

  final String pondId;

  @override
  Widget build(BuildContext context) {
    final store = PondScope.of(context);
    final pond = store.book.pondById(pondId);
    final text = pond == null
        ? 'This pond is no longer in the log.'
        : exportPondHistory(store.book, pond, store.today());
    return Scaffold(
      appBar: AppBar(
        title: const Text('History preview'),
        actions: [
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy),
            onPressed: () => copyText(context, text),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/export.dart';
import '../domain/harvest_check.dart';
import '../domain/model.dart';
import '../domain/quantity.dart';
import '../domain/replay.dart';
import 'app_scope.dart';
import 'common.dart';
import 'entry_form.dart';
import 'theme.dart';

class CropScreen extends StatelessWidget {
  const CropScreen({required this.cropId, super.key});

  final String cropId;

  @override
  Widget build(BuildContext context) {
    final store = PondScope.of(context);
    final book = store.book;
    final crop = book.cropById(cropId);
    if (crop == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This crop is no longer in the log.')),
      );
    }
    final pond = book.pondById(crop.pondId);
    final today = store.today();
    final check = HarvestCheck.of(crop, book, today);
    final all = book.entriesOf(crop.id)..sort(byEventThenRecorded);
    final totals = CropTotals.of(all);
    final locked = store.damagedData != null;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text('${pond?.name ?? ''} · ${crop.name}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          StorageBanners(
            damaged: locked,
            saveError: store.saveError,
            persistent: store.isPersistent,
          ),
          Text('${crop.species} · stocked ${crop.stockingDate}'),
          const SizedBox(height: 12),
          Notice(
            tone: toneOf(check),
            title: check.headline,
            lines: check.details(),
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Planned harvest: ${crop.plannedHarvest ?? 'not set'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: toneOf(
                        check,
                      ).foreground(Theme.of(context).colorScheme),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: locked ? null : () => _setHarvest(context, crop),
                    child: Text(
                      crop.plannedHarvest == null
                          ? 'Set harvest date'
                          : 'Change',
                    ),
                  ),
                ],
              ),
            ),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('How the withdrawal clock counts'),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(clockRule),
              ),
            ],
          ),
          if (check.clocks.isNotEmpty) ...[
            Text('Withdrawal clocks', style: text.titleLarge),
            const SizedBox(height: 6),
            for (final c in check.clocks) _ClockTile(clock: c, today: today),
            const SizedBox(height: 12),
          ],
          Text('This crop so far', style: text.titleLarge),
          const SizedBox(height: 6),
          _Facts(
            rows: [
              (
                'Feed',
                '${formatFixed(totals.feedGrams, feedScale)} kg on '
                    '${plural(totals.feedDays, 'day')}',
              ),
              (
                'Feed today',
                '${formatFixed(totals.feedByDay[today] ?? 0, feedScale)} kg',
              ),
              ('Water readings', '${totals.waterReadings.length}'),
              (
                'Lowest DO',
                totals.lowestDo == null
                    ? 'none logged'
                    : '${formatFixed(totals.lowestDo!.doCenti!, doScale)} mg/L '
                          '(${totals.lowestDo!.date} ${totals.lowestDo!.time})',
              ),
              ('Water exchanges', '${totals.exchanges.length}'),
              ('Other inputs', '${totals.inputs.length}'),
              ('Medicine courses', '${totals.medicines.length}'),
            ],
          ),
          const SizedBox(height: 16),
          Text('Log', style: text.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in EntryKind.values.where(
                (k) => k != EntryKind.voided,
              ))
                FilledButton.tonal(
                  onPressed: locked
                      ? null
                      : () => openEntryForm(context, crop.id, k),
                  child: Text(k.label),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Entries (${all.length})', style: text.titleLarge),
          Text(
            'Newest first. Entries are never edited or deleted: tap one to '
            'correct it or strike it out, with a reason.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 8),
          if (all.isEmpty) const Text('Nothing logged for this crop yet.'),
          for (final e in all.reversed) _EntryTile(entry: e, all: all),
          if (all.isEmpty) ...[
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: locked
                  ? null
                  : () async {
                      final ok = await confirm(
                        context,
                        'Remove ${crop.name}?',
                        'Nothing is logged against it, so nothing is lost.',
                        'Remove',
                      );
                      if (!ok || !context.mounted) return;
                      final err = await store.deleteCrop(crop.id);
                      if (!context.mounted) return;
                      if (err != null) {
                        showMessage(context, err);
                      } else {
                        Navigator.pop(context);
                      }
                    },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove this empty crop'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _setHarvest(BuildContext context, Crop crop) async {
    final store = PondScope.of(context);
    final v = await askText(
      context,
      title: 'Planned harvest date',
      label: 'yyyy-mm-dd (leave empty to clear)',
      initial: crop.plannedHarvest ?? '',
      hint: 'e.g. 2027-05-20',
    );
    if (v == null || !context.mounted) return;
    final err = await store.setPlannedHarvest(
      crop.id,
      v.trim().isEmpty ? null : v.trim(),
    );
    if (err != null && context.mounted) showMessage(context, err);
  }
}

class _ClockTile extends StatelessWidget {
  const _ClockTile({required this.clock, required this.today});

  final WithdrawalClock clock;
  final String today;

  @override
  Widget build(BuildContext context) {
    final e = clock.entry;
    final left = clock.daysLeft(today);
    final String status;
    final Tone tone;
    if (!clock.known) {
      status = 'Withdrawal period NOT ENTERED — cannot say when clear';
      tone = Tone.bad;
    } else if (left! > 0) {
      status = 'Clear from ${clock.clearFrom} · ${plural(left, 'day')} to go';
      tone = Tone.warn;
    } else {
      status = 'Withdrawal ended · clear from ${clock.clearFrom}';
      tone = Tone.ok;
    }
    final s = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: tone.background(s),
      child: ListTile(
        leading: Icon(tone.icon, color: tone.foreground(s)),
        title: Text(
          '${e.name} (${e.activeIngredient})',
          style: TextStyle(color: tone.foreground(s)),
        ),
        subtitle: Text(
          'Last dose ${e.courseEnd} · '
          '${e.withdrawalDays == null ? 'withdrawal not known' : plural(e.withdrawalDays!, 'day')}\n$status',
          style: TextStyle(color: tone.foreground(s)),
        ),
      ),
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            for (final (k, v) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                // Label above value on a narrow phone, side by side when wide.
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(k),
                      Text(
                        v,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.all});

  final LogEntry entry;
  final List<LogEntry> all;

  @override
  Widget build(BuildContext context) {
    final status = statusOf(entry, all);
    final s = Theme.of(context).colorScheme;
    final gone =
        status == EntryStatus.corrected || status == EntryStatus.struckOut;
    final tag = switch (status) {
      EntryStatus.counts => entry.isCorrection ? 'CORRECTION' : null,
      EntryStatus.corrected => 'REPLACED',
      EntryStatus.struckOut => 'STRUCK OUT',
      EntryStatus.strikeOut => 'STRIKE-OUT',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => showEntry(context, entry),
        title: Text(
          '${entry.date} · ${entry.kind.label}',
          style: TextStyle(
            decoration: gone ? TextDecoration.lineThrough : null,
            color: gone ? s.onSurfaceVariant : null,
          ),
        ),
        subtitle: Text(
          [
            describe(entry),
            ?tag,
            if (entry.reason.isNotEmpty) 'Reason: ${entry.reason}',
          ].join('\n'),
        ),
      ),
    );
  }
}

/// One entry's full detail, with the only two things that can be done to
/// it: correct it (a new entry replaces it) or strike it out.
Future<void> showEntry(BuildContext context, LogEntry e) {
  final store = PondScope.of(context);
  final all = store.book.entriesOf(e.cropId);
  final status = statusOf(e, all);
  final replacement = replacementOf(e, all);
  final open = status == EntryStatus.counts && store.damagedData == null;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(e.kind.label, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(describe(e)),
            const SizedBox(height: 8),
            Text('Event date (as you stated it): ${e.date}'),
            Text('Recorded on this phone: ${_local(e.recordedAt)}'),
            if (e.purpose.isNotEmpty) Text('For: ${e.purpose}'),
            if (e.prescribedBy.isNotEmpty)
              Text('Advised by: ${e.prescribedBy}'),
            if (e.note.isNotEmpty) Text('Note: ${e.note}'),
            if (e.supersedes != null) Text('Replaces entry ${e.supersedes}'),
            if (e.reason.isNotEmpty) Text('Reason: ${e.reason}'),
            if (e.bannedAtEntry.isNotEmpty)
              Text(
                'On the banned list when saved: ${e.bannedAtEntry.join(', ')}',
              ),
            if (replacement != null)
              Text(
                '${status == EntryStatus.struckOut ? 'Struck out' : 'Replaced'} '
                'by ${replacement.id} on ${_local(replacement.recordedAt)}'
                '${replacement.reason.isEmpty ? '' : ': ${replacement.reason}'}',
              ),
            Text('Entry id: ${e.id}', style: Theme.of(ctx).textTheme.bodySmall),
            if (open) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  openEntryForm(context, e.cropId, e.kind, correcting: e);
                },
                child: const Text('Correct this entry'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final reason = await askText(
                    ctx,
                    title: 'Strike out this entry',
                    label: 'Why? (required)',
                    hint: 'e.g. logged in the wrong pond',
                    action: 'Strike out',
                  );
                  if (reason == null) return;
                  final p = await store.strikeOut(e.id, reason);
                  if (!ctx.mounted) return;
                  if (p.isEmpty) {
                    Navigator.pop(ctx);
                  } else {
                    showMessage(ctx, p.join(' '));
                  }
                },
                child: const Text('Strike out (made in error)'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

String _local(String utc) {
  final t = DateTime.tryParse(utc)?.toLocal();
  if (t == null) return utc;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${isoOf(t)} ${two(t.hour)}:${two(t.minute)}';
}

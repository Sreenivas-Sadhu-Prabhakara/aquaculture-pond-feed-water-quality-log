import 'package:flutter/material.dart';

import '../data/pond_store.dart';
import '../domain/harvest_check.dart';
import '../domain/model.dart';
import '../domain/quantity.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

Future<void> openEntryForm(
  BuildContext context,
  String cropId,
  EntryKind kind, {
  LogEntry? correcting,
}) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) =>
        EntryForm(cropId: cropId, kind: kind, correcting: correcting),
  ),
);

/// One form for every kind of entry. Nothing reaches the log until Save,
/// and Save goes through the store's validation.
class EntryForm extends StatefulWidget {
  const EntryForm({
    required this.cropId,
    required this.kind,
    this.correcting,
    super.key,
  });

  final String cropId;
  final EntryKind kind;
  final LogEntry? correcting;

  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  final Map<String, TextEditingController> _c = {};
  String? _unit;
  bool _withdrawalUnknown = false;
  List<String> _problems = const [];
  bool _saving = false;

  TextEditingController c(String key) =>
      _c.putIfAbsent(key, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    final o = widget.correcting;
    if (o == null) return;
    // Prefill from the entry being corrected; the farmer changes what was
    // wrong and gives the reason.
    String q(int? v, int s) => v == null ? '' : formatFixed(v, s);
    c('date').text = o.date;
    c('note').text = o.note;
    c('feed').text = q(o.feedGrams, feedScale);
    c('feedName').text = o.feedName;
    c('time').text = o.time;
    c('do').text = q(o.doCenti, doScale);
    c('ph').text = q(o.phCenti, phScale);
    c('sal').text = q(o.salinityDeci, salinityScale);
    c('tan').text = q(o.tanMilli, tanScale);
    c('pct').text = o.exchangePercent?.toString() ?? '';
    c('name').text = o.name;
    c('ai').text = o.activeIngredient;
    c('qty').text = q(o.qtyMilli, qtyScale);
    c('purpose').text = o.purpose;
    c('last').text = o.lastDoseDate;
    c('wd').text = o.withdrawalDays?.toString() ?? '';
    c('by').text = o.prescribedBy;
    _unit = quantityUnits.contains(o.unit) ? o.unit : null;
    _withdrawalUnknown =
        o.kind == EntryKind.medicine && o.withdrawalDays == null;
  }

  @override
  void dispose() {
    for (final x in _c.values) {
      x.dispose();
    }
    super.dispose();
  }

  /// Parses a field; records a problem when text is there but unreadable.
  int? _fixed(String key, int scale, String label, List<String> problems) {
    final t = c(key).text.trim();
    if (t.isEmpty) return null;
    final v = parseFixed(t, scale);
    if (v == null) {
      problems.add(
        '$label: write a plain number'
        '${scale > 0 ? ' with at most $scale decimals' : ''}.',
      );
    }
    return v;
  }

  Future<void> _save(PondStore store) async {
    final problems = <String>[];
    final k = widget.kind;
    final wdText = c('wd').text.trim();
    int? wd;
    if (k == EntryKind.medicine && !_withdrawalUnknown) {
      wd = int.tryParse(wdText);
      if (wd == null) {
        problems.add(
          'Enter the withdrawal period in whole days from the label or '
          'your vet, or tick "not known".',
        );
      }
    }
    final draft = LogEntry(
      id: '',
      cropId: widget.cropId,
      kind: k,
      date: c('date').text.trim(),
      recordedAt: '',
      supersedes: widget.correcting?.id,
      reason: c('reason').text,
      note: c('note').text,
      feedGrams: _fixed('feed', feedScale, 'Feed', problems),
      feedName: c('feedName').text,
      time: c('time').text.trim(),
      doCenti: _fixed('do', doScale, 'Dissolved oxygen', problems),
      phCenti: _fixed('ph', phScale, 'pH', problems),
      salinityDeci: _fixed('sal', salinityScale, 'Salinity', problems),
      tanMilli: _fixed('tan', tanScale, 'Total ammonia-N', problems),
      exchangePercent: _fixed('pct', 0, 'Exchange', problems),
      name: c('name').text,
      activeIngredient: c('ai').text,
      qtyMilli: _fixed('qty', qtyScale, 'Quantity', problems),
      unit: _unit ?? '',
      purpose: c('purpose').text,
      lastDoseDate: c('last').text.trim(),
      withdrawalDays: wd,
      prescribedBy: c('by').text,
    );
    if (problems.isNotEmpty) {
      setState(() => _problems = problems);
      return;
    }
    setState(() => _saving = true);
    final result = await store.addEntry(draft);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _problems = result;
    });
    if (result.isEmpty) {
      showMessage(context, '${k.label} saved.');
      Navigator.pop(context);
    }
  }

  Widget _field(
    String key,
    String label, {
    String? hint,
    String? helper,
    bool number = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c(key),
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      maxLines: lines,
      onChanged: key == 'name' || key == 'ai' ? (_) => setState(() {}) : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 3,
      ),
    ),
  );

  Widget _unitPicker() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      initialValue: _unit,
      decoration: const InputDecoration(labelText: 'Unit'),
      hint: const Text('Pick a unit'),
      items: [
        for (final u in quantityUnits)
          DropdownMenuItem(value: u, child: Text(u)),
      ],
      onChanged: (v) => setState(() => _unit = v),
    ),
  );

  List<Widget> _kindFields(PondStore store) {
    switch (widget.kind) {
      case EntryKind.feed:
        return [
          _field('feed', 'Feed given (kg)', hint: 'e.g. 12.5', number: true),
          _field('feedName', 'Feed brand / size (optional)'),
        ];
      case EntryKind.water:
        return [
          _field(
            'time',
            'Time of reading (HH:MM, 24-hour)',
            hint: 'e.g. 05:30',
            helper:
                'Required. Oxygen is lowest before dawn, so a reading '
                'means little without its time.',
          ),
          _field(
            'do',
            'Dissolved oxygen (mg/L)',
            hint: 'e.g. 4.5',
            number: true,
          ),
          _field('ph', 'pH', hint: 'e.g. 7.8', number: true),
          _field('sal', 'Salinity (ppt)', hint: 'e.g. 15', number: true),
          _field(
            'tan',
            'Total ammonia-N, TAN (mg/L)',
            hint: 'e.g. 0.25',
            number: true,
            helper:
                'Total ammonia-nitrogen as most kits report it — not '
                'un-ionised NH3.',
          ),
        ];
      case EntryKind.exchange:
        return [
          _field(
            'pct',
            'Water exchanged (% of the pond)',
            hint: 'e.g. 10',
            number: true,
          ),
        ];
      case EntryKind.input:
        return [
          _field('name', 'Input', hint: 'e.g. agricultural lime, probiotic'),
          _field('qty', 'Quantity', hint: 'e.g. 25', number: true),
          _unitPicker(),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'If the pack states a withdrawal period, log it as a medicine '
              'instead so its clock is tracked.',
            ),
          ),
        ];
      case EntryKind.medicine:
        final banned = bannedMatches(
          c('name').text,
          c('ai').text,
          store.book.bannedList,
        );
        final alike = bannedLookAlikes(
          c('name').text,
          c('ai').text,
          store.book.bannedList,
        );
        return [
          _field('name', 'Product name (as on the pack)'),
          _field(
            'ai',
            'Active ingredient (from the label)',
            hint: 'e.g. oxytetracycline',
            helper: 'This is what a residue test looks for.',
          ),
          if (banned.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice(
                tone: Tone.bad,
                title: 'On your banned list: ${banned.join(', ')}',
                lines: const [
                  'You can still log it — the record must be true — but a '
                      'withdrawal period does not make it acceptable.',
                ],
              ),
            ),
          if (alike.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice(
                tone: Tone.warn,
                title: 'Spelt close to: ${alike.join(', ')}',
                lines: const ['Check whether it is the same substance.'],
              ),
            ),
          if (store.book.bannedList.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Notice(
                tone: Tone.warn,
                title: 'Your banned list is empty',
                lines: [
                  'Nothing is being checked against it. Add it in Settings.',
                ],
              ),
            ),
          _field('qty', 'Dose quantity', hint: 'e.g. 2', number: true),
          _unitPicker(),
          _field('purpose', 'Given for (optional)', hint: 'e.g. disease seen'),
          _field(
            'last',
            'Last dose day (yyyy-mm-dd)',
            helper:
                'Leave empty for a single dose. The withdrawal clock runs '
                'from this day.',
          ),
          _field(
            'wd',
            'Withdrawal period (days)',
            number: true,
            helper:
                'From the product label or your vet. This app holds no drug '
                'data and never guesses it.',
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _withdrawalUnknown,
            onChanged: (v) => setState(() => _withdrawalUnknown = v ?? false),
            title: const Text('Withdrawal period not known'),
            subtitle: const Text(
              'The harvest check will then say it cannot clear this crop.',
            ),
          ),
          _field('by', 'Advised by (vet / technician, optional)'),
        ];
      case EntryKind.voided:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = PondScope.of(context);
    final k = widget.kind;
    final correcting = widget.correcting;
    return Scaffold(
      appBar: AppBar(
        title: Text(correcting == null ? k.label : 'Correct: ${k.label}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (correcting != null) ...[
            const Notice(
              tone: Tone.info,
              title: 'A correction is a new entry',
              lines: [
                'The original stays in the log, marked as replaced, with your '
                    'reason. Totals use the correction from now on.',
              ],
            ),
            const SizedBox(height: 12),
            _field(
              'reason',
              'Why is it being corrected? (required)',
              hint: 'e.g. typed 50 kg for 5 kg',
            ),
          ],
          _field(
            'date',
            k == EntryKind.medicine
                ? 'First dose day (yyyy-mm-dd)'
                : 'Date (yyyy-mm-dd)',
            hint: 'leave empty for today',
            helper: 'Empty means the day you press Save.',
          ),
          ..._kindFields(store),
          _field('note', 'Note (optional)', lines: 2),
          if (_problems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice(
                tone: Tone.bad,
                title: 'Not saved',
                lines: _problems,
              ),
            ),
          FilledButton(
            onPressed: _saving ? null : () => _save(store),
            child: Text(
              correcting == null ? 'Save to the log' : 'Save correction',
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../data/pond_repository.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  TextEditingController? _list;
  TextEditingController? _source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final book = PondScope.of(context).book;
    _list ??= TextEditingController(text: book.bannedList.join('\n'));
    _source ??= TextEditingController(text: book.bannedListSource);
  }

  @override
  void dispose() {
    _list?.dispose();
    _source?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = PondScope.of(context);
    final book = store.book;
    final text = Theme.of(context).textTheme;
    final damaged = store.damagedData;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (damaged != null) ...[
            Notice(
              tone: Tone.bad,
              title: 'The saved log could not be read',
              lines: const [
                'Copy the damaged data and keep it (send it to yourself). '
                    'Someone may be able to recover entries from it. Only then '
                    'start a new log — that deletes the damaged data from this '
                    'phone.',
              ],
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => copyText(context, damaged),
                      child: const Text('Copy damaged data'),
                    ),
                    OutlinedButton(
                      onPressed: () => _deleteAll(context, damaged: true),
                      child: const Text('Start a new log'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text('Farm', style: text.titleLarge),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              book.farmName.isEmpty ? 'Farm name not set' : book.farmName,
            ),
            subtitle: const Text('Printed at the top of every export.'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: damaged != null
                ? null
                : () async {
                    final v = await askText(
                      context,
                      title: 'Farm name',
                      label: 'Farm or operator name',
                      initial: book.farmName,
                    );
                    if (v != null) await store.setFarmName(v);
                  },
          ),
          const SizedBox(height: 16),
          Text('Banned-substance list', style: text.titleLarge),
          const SizedBox(height: 6),
          const Text(
            'This app ships with this list EMPTY: it holds no drug data of '
            'its own. Type in, one per line, the substances on the official '
            'list you were given — in India the Coastal Aquaculture '
            'Authority\'s list of banned antibiotics and pharmacologically '
            'active substances, plus any your processor or buyer names; in '
            'the Philippines the BFAR, BAI and DOH orders that apply to you. '
            'Medicines are matched by name, ignoring case and spaces. A '
            'substance listed under a group name (e.g. "nitrofurans") will '
            'NOT match its members (e.g. furazolidone) unless you list them.',
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _list,
            minLines: 4,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: 'One substance per line',
              hintText: 'type each name from your official list',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _source,
            decoration: const InputDecoration(
              labelText: 'Where this list comes from, and its date',
              hintText: 'document name, issuer, date',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: damaged != null
                ? null
                : () async {
                    final err = await store.setBannedList(
                      _list!.text.split('\n'),
                      _source!.text,
                    );
                    if (!context.mounted) return;
                    showMessage(
                      context,
                      err ??
                          'Banned list saved: ${store.book.bannedList.length} substances.',
                    );
                  },
            child: const Text('Save banned list'),
          ),
          const SizedBox(height: 6),
          const Text(
            'Medicines already logged keep the matches they had when saved, '
            'so removing a name here cannot make a past use read clean.',
          ),
          const SizedBox(height: 24),
          Text('Where your log is kept', style: text.titleLarge),
          const SizedBox(height: 6),
          Text(
            'On this phone only, in the app\'s own storage '
            '(key ${PondRepository.storageKey}). There is no cloud backup '
            'and no sync: it cannot be opened on a second phone, and if '
            'this phone is lost or reset the log goes with it. Share each '
            'pond\'s history now and then as your backup. Anyone who can '
            'unlock this phone and open the app can read the log.',
          ),
          const SizedBox(height: 24),
          Text('What this app does not do', style: text.titleLarge),
          const SizedBox(height: 6),
          const Text(
            '• It holds no withdrawal periods, residue limits (MRLs) or '
            'banned lists of its own. Every figure is what you entered.\n'
            '• It is not a residue test. "No medicine recorded" means '
            'nothing was written here, not that the crop is residue-free.\n'
            '• The export is this app\'s own working layout, not a form '
            'prescribed by CAA, BFAR, a processor or a buyer.\n'
            '• It does not register ponds or check registration numbers.\n'
            '• Entries are append-only on this phone but are not '
            'tamper-evident: anyone with the phone could alter the stored '
            'data with the right tools.\n'
            '• It sends nothing anywhere. Sharing goes through your phone\'s '
            'own share sheet, to the app you choose.',
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => _deleteAll(context, damaged: false),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete everything on this phone'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAll(BuildContext context, {required bool damaged}) async {
    final store = PondScope.of(context);
    final ok = await confirm(
      context,
      damaged ? 'Start a new log?' : 'Delete the whole log?',
      damaged
          ? 'The damaged data will be deleted from this phone. Copy it first '
                'if you have not.'
          : 'Every pond, crop and entry on this phone will be deleted. There '
                'is no copy anywhere else.',
      'Delete',
    );
    if (!ok) return;
    await store.deleteEverything();
    _list?.text = '';
    _source?.text = '';
  }
}

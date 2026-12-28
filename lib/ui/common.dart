import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/harvest_check.dart';
import 'theme.dart';

/// A coloured box with an icon and text: the one way findings are shown.
class Notice extends StatelessWidget {
  const Notice({
    required this.tone,
    required this.title,
    this.lines = const <String>[],
    this.child,
    super.key,
  });

  final Tone tone;
  final String title;
  final List<String> lines;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final fg = tone.foreground(s);
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.background(s),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(tone.icon, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: fg),
                  ),
                ),
              ],
            ),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l, style: TextStyle(color: fg)),
              ),
            ?child,
          ],
        ),
      ),
    );
  }
}

/// The tone of a harvest check's headline.
Tone toneOf(HarvestCheck c) {
  if (c.blocking) return Tone.bad;
  if (c.findings.contains(Finding.clearOfRecorded) &&
      !c.findings.contains(Finding.bannedLookAlike)) {
    return Tone.ok;
  }
  return Tone.warn;
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Hands [text] to the phone's share sheet; falls back to the clipboard.
/// The app itself sends nothing anywhere.
Future<void> shareText(
  BuildContext context,
  String text,
  String subject,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  } on Exception {
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('No share sheet on this phone. Copied instead.'),
      ),
    );
  }
}

Future<void> copyText(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger?.showSnackBar(const SnackBar(content: Text('Copied.')));
}

/// Asks for one line of text; returns null on cancel.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? hint,
  String action = 'Save',
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: Text(action),
        ),
      ],
    ),
  );
}

/// Asks to confirm something that cannot be undone.
Future<bool> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The banners every screen shows when storage is not doing its job.
class StorageBanners extends StatelessWidget {
  const StorageBanners({
    required this.damaged,
    required this.saveError,
    required this.persistent,
    super.key,
  });

  final bool damaged;
  final String? saveError;
  final bool persistent;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (damaged)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Notice(
              tone: Tone.bad,
              title: 'The saved log could not be read',
              lines: [
                'It was not opened as empty and nothing will be written over '
                    'it. Open Settings to copy the damaged data out, then '
                    'decide whether to start a new log.',
              ],
            ),
          ),
        if (saveError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Notice(tone: Tone.bad, title: saveError!),
          ),
        if (!persistent)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Notice(
              tone: Tone.warn,
              title: 'This phone gave the app no storage',
              lines: ['Nothing you enter can be kept.'],
            ),
          ),
      ],
    );
  }
}

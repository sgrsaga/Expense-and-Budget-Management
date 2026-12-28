import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'files.dart';
import 'theme.dart';

/// Saves everything in the app as one file, and brings it back.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;
  String? _error;
  int? _last;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  Future<void> _loadLast() async {
    final last = await AppScope.read(context).lastBackup();
    if (mounted) setState(() => _last = last);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = 'That did not work: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backup({required bool save}) => _run(() async {
        final state = AppScope.read(context);
        final messenger = ScaffoldMessenger.of(context);
        final bytes = await state.backup();
        final name = 'budget-backup-${isoDay(state.today)}.json';
        const type = 'application/json';
        final done = save
            ? await saveFile(name, type, bytes)
            : await shareFile(name, type, bytes);
        if (!done) return;
        await state.backedUp();
        await _loadLast();
        if (save) showMessage(messenger, 'Backup saved.');
      });

  Future<void> _restore() => _run(() async {
        final state = AppScope.read(context);
        final navigator = Navigator.of(context);
        final messenger = ScaffoldMessenger.of(context);
        final file = await openFile();
        if (file == null) return;
        final backup = AppState.readBackup(file.$2);
        if (!mounted) return;
        final agreed = !state.hasProfile ||
            await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Replace everything in the app?'),
                    content: Text(
                        'The backup is from ${fullDay(backup.created)}. It has '
                        '${backup.entries} ${backup.entries == 1 ? 'entry' : 'entries'} in ${backup.profiles.join(', ')}.\n\n'
                        'It replaces all profiles and entries now on this phone. Anything added since the backup is lost.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel')),
                      TextButton(
                          style: TextButton.styleFrom(
                              foregroundColor: Theme.of(context).colorScheme.error),
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Replace')),
                    ],
                  ),
                ) ==
                true;
        if (!agreed) return;
        final undo = await state.restore(backup);
        navigator.pop();
        showMessage(messenger, 'Backup restored.', undo);
      });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        if (state.hasProfile) ...[
          SectionTitle('Back up',
              subtitle: _last == null
                  ? 'No backup made yet.'
                  : 'Last backup: ${fullDay(_last!)}.'),
          const Text(
              'One file with every profile, budget and entry. Keep it somewhere other than this phone, such as Google Drive or your computer. Anyone who opens the file can read it.'),
          const SizedBox(height: 14),
          Row(spacing: 10, children: [
            Expanded(
              child: FilledButton(
                  onPressed: _busy ? null : () => _backup(save: true),
                  child: const Text('Save')),
            ),
            Expanded(
              child: OutlinedButton(
                  style: outlinedStyle(context),
                  onPressed: _busy ? null : () => _backup(save: false),
                  child: const Text('Share')),
            ),
          ]),
        ],
        const SectionTitle('Restore'),
        Text(state.hasProfile
            ? 'Brings back a backup file, and replaces what is in the app now.'
            : 'Brings back a backup file from this app, on this phone or an old one.'),
        const SizedBox(height: 14),
        OutlinedButton(
            style: outlinedStyle(context),
            onPressed: _busy ? null : _restore,
            child: const Text('Choose a backup file')),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: colors.danger))),
          ),
      ]),
    );
  }
}

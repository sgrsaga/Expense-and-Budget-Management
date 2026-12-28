import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/money.dart';
import '../core/vat.dart';
import 'backup_screen.dart';
import 'category_icon.dart';
import 'common.dart';
import 'export_screen.dart';
import 'import_screen.dart';
import 'lock_screens.dart';
import 'theme.dart';
import 'theme_screen.dart';

String profileIcon(ProfileKind kind) =>
    kind == ProfileKind.personal ? 'home' : 'shop';

String profileLabel(ProfileKind kind) =>
    kind == ProfileKind.personal ? 'Personal' : 'Business';

/// Switch between profiles, edit the open one or add another.
class ProfileSheet extends StatelessWidget {
  const ProfileSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void open(Widget screen) {
      final navigator = Navigator.of(context)..pop();
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    return SafeArea(
      child: ListView(shrinkWrap: true, children: [
        for (final p in state.profiles)
          ListTile(
            leading: CategoryIcon(profileIcon(p.kind)),
            title: Text(p.name),
            subtitle: Text('${profileLabel(p.kind)}, ${p.currency}'),
            selected: p.id == state.profile.id,
            trailing: p.id == state.profile.id ? const Icon(Icons.check) : null,
            onTap: () {
              Navigator.of(context).pop();
              state.switchProfile(p.id);
            },
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text('Edit ${state.profile.name}'),
          onTap: () => open(const ProfileForm(editing: true)),
        ),
        ListTile(
          leading: const Icon(Icons.palette_outlined),
          title: const Text('Theme'),
          subtitle: Text(appThemes[state.profile.theme]?.$1 ?? ''),
          onTap: () => open(const ThemeScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Add a profile'),
          onTap: () => open(const ProfileForm()),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.ios_share),
          title: const Text('Reports and export'),
          subtitle: const Text('Every entry, as a spreadsheet or PDF'),
          onTap: () => open(const ExportScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.upload_file_outlined),
          title: const Text('Import a spreadsheet'),
          subtitle: const Text('CSV, Excel or ODS from another app'),
          onTap: () => open(const ImportScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.settings_backup_restore),
          title: const Text('Backup and restore'),
          subtitle: const Text('Every profile, in one file'),
          onTap: () => open(const BackupScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: const Text('App lock'),
          subtitle: Text(LockScope.of(context).enabled ? 'On' : 'Off'),
          onTap: () => open(const AppLockScreen()),
        ),
      ]),
    );
  }
}

/// Sets up a new profile, or edits the open one. Also the first screen of a
/// new installation.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, this.editing = false, this.firstRun = false});
  final bool editing;
  final bool firstRun;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final _name = TextEditingController();
  ProfileKind _kind = ProfileKind.personal;
  String _currency = defaultCurrency;
  bool _vatRegistered = false;
  final _vatRate = TextEditingController(text: rateText(defaultVatRate));
  int _startDay = 1;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.editing) {
      final p = AppScope.read(context).profile;
      _name.text = p.name;
      _kind = p.kind;
      _currency = p.currency;
      _vatRegistered = p.vatRegistered;
      _vatRate.text = rateText(p.vatRate);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _vatRate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context), navigator = Navigator.of(context);
    final rate = parseRate(_vatRate.text);
    if (rate == null) {
      setState(() => _error = 'Enter the VAT rate as a percentage, such as 18.');
      return;
    }
    final typed = _name.text.trim();
    final name = typed.isEmpty ? profileLabel(_kind) : typed;
    setState(() => _saving = true);
    if (widget.editing) {
      await state.updateProfile(
          name: name,
          currency: _currency,
          vatRegistered: _vatRegistered,
          vatRate: rate);
    } else {
      await state.createProfile(
          name: name,
          kind: _kind,
          currency: _currency,
          startDay: _startDay,
          vatRegistered: _kind == ProfileKind.business && _vatRegistered,
          vatRate: rate);
    }
    if (!widget.firstRun) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final locked = widget.editing && AppScope.of(context).currencyLocked;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.editing
              ? 'Edit profile'
              : widget.firstRun
                  ? 'Set up your budget'
                  : 'New profile')),
      bottomNavigationBar: BottomAction(
        label: widget.editing ? 'Save profile' : 'Create profile',
        error: _error,
        onPressed: _saving ? null : _save,
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        if (!widget.editing) ...[
          const SectionTitle('What is this budget for?'),
          SegmentedButton<ProfileKind>(
            segments: [
              for (final k in ProfileKind.values)
                ButtonSegment(value: k, label: Text(profileLabel(k)))
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
        ],
        const SectionTitle('Name'),
        TextField(
          controller: _name,
          maxLength: 24,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: profileLabel(_kind), counterText: ''),
        ),
        SectionTitle('Currency',
            subtitle: locked
                ? 'Fixed, because this profile already has amounts in it.'
                : 'You can change it until you enter the first amount.'),
        DropdownButtonFormField<String>(
          initialValue: _currency,
          isExpanded: true,
          items: [
            for (final c in currencies)
              DropdownMenuItem(value: c.code, child: Text('${c.name} (${c.code})'))
          ],
          onChanged: locked
              ? null
              : (v) => setState(() {
                    _currency = v!;
                    _error = null;
                  }),
        ),
        if (_kind == ProfileKind.business) ...[
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('VAT registered'),
            subtitle: const Text(
                'Adds VAT to entries, and leaves it out of your profit.'),
            value: _vatRegistered,
            onChanged: (v) => setState(() => _vatRegistered = v),
          ),
          if (_vatRegistered)
            TextField(
              controller: _vatRate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Usual VAT rate', suffixText: '%'),
            ),
        ],
        if (!widget.editing) ...[
          const SectionTitle('Start every month on day',
              subtitle: 'Pick your payday, or whichever day your money resets.'),
          StartDayPicker(
              value: _startDay, onChanged: (d) => setState(() => _startDay = d)),
        ],
        if (widget.firstRun)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: OutlinedButton(
              style: outlinedStyle(context),
              onPressed: () => openScreen(context, const BackupScreen()),
              child: const Text('Restore a backup instead'),
            ),
          ),
      ]),
    );
  }
}

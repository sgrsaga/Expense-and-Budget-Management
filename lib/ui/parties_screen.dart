import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'common.dart';
import 'theme.dart';

String _heading(PartyKind kind) =>
    kind == PartyKind.supplier ? 'Suppliers' : 'Customers and sources';

/// Everyone the business pays or is paid by, with totals for the month on
/// screen.
class PartiesScreen extends StatelessWidget {
  const PartiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final entries = <Entry>[
      for (final e in <Entry>[...ledger.expenses, ...ledger.income])
        if (e.day >= state.viewFirst && e.day <= state.viewLast) e
    ];
    int total(Party p) => entries
        .where((e) => e.partyId == p.id)
        .fold(0, (t, e) => t + e.amount);

    return Scaffold(
      appBar: AppBar(title: const Text('Suppliers and customers')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const Align(alignment: Alignment.centerLeft, child: MonthBar()),
        for (final kind in PartyKind.values) ...[
          SectionTitle(_heading(kind)),
          for (final p in ledger.parties.where((p) => p.kind == kind))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.name),
              subtitle: p.tin.isEmpty ? null : Text('TIN ${p.tin}'),
              trailing: Text(state.money(total(p)),
                  style: const TextStyle(fontSize: 16, fontFeatures: figures)),
              onTap: () => openScreen(context, PartyForm(kind: kind, party: p)),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openScreen(context, PartyForm(kind: kind)),
              icon: const Icon(Icons.add),
              label: Text(
                  kind == PartyKind.supplier ? 'Add supplier' : 'Add customer'),
            ),
          ),
        ],
      ]),
    );
  }
}

class PartyForm extends StatefulWidget {
  const PartyForm({super.key, required this.kind, this.party});
  final PartyKind kind;
  final Party? party;

  @override
  State<PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends State<PartyForm> {
  late final _name = TextEditingController(text: widget.party?.name);
  late final _tin = TextEditingController(text: widget.party?.tin);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _tin.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context), navigator = Navigator.of(context);
    final name = _name.text.trim();
    final same = state.findParty(widget.kind, name);
    if (name.isEmpty || (same != null && same.id != widget.party?.id)) {
      setState(() => _error =
          name.isEmpty ? 'Enter a name.' : 'You already have $name in this list.');
      return;
    }
    await state.saveParty(Party(
        id: widget.party?.id ?? state.newId(),
        profileId: state.profile.id,
        kind: widget.kind,
        name: name,
        tin: _tin.text.trim()));
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final noun = widget.kind == PartyKind.supplier ? 'supplier' : 'customer';
    return Scaffold(
      appBar:
          AppBar(title: Text(widget.party == null ? 'New $noun' : 'Edit $noun')),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: BottomAction(label: 'Save $noun', error: _error, onPressed: _save),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        TextField(
          controller: _name,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name', counterText: ''),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _tin,
          maxLength: 20,
          decoration: const InputDecoration(
              labelText: 'TIN (optional)', counterText: ''),
        ),
      ]),
    );
  }
}

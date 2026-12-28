import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/money.dart';
import '../core/vat.dart';
import 'common.dart';
import 'theme.dart';

enum VatMode { usual, none, otherRate, otherAmount }

/// What the user picked in a [VatField], before it is turned into an amount.
class VatChoice {
  const VatChoice(this.mode, [this.text = '']);
  final VatMode mode;
  final String text;

  factory VatChoice.of(Vat vat, int usualRate, Currency currency) =>
      switch (vat.rate) {
        null => VatChoice(VatMode.otherAmount, currency.toInput(vat.amount)),
        0 => const VatChoice(VatMode.none),
        final r when r == usualRate => const VatChoice(VatMode.usual),
        final r => VatChoice(VatMode.otherRate, rateText(r)),
      };

  /// The VAT inside [total], or null while the typed text is not usable.
  Vat? resolve(int total, int usualRate, Currency currency) {
    switch (mode) {
      case VatMode.usual:
        return Vat.within(total, usualRate);
      case VatMode.none:
        return Vat.none;
      case VatMode.otherRate:
        final rate = parseRate(text);
        return rate == null ? null : Vat.within(total, rate);
      case VatMode.otherAmount:
        final amount = currency.parse(text);
        return amount == null || amount > total ? null : Vat(null, amount);
    }
  }
}

class VatField extends StatelessWidget {
  const VatField(
      {super.key,
      required this.value,
      required this.total,
      required this.onChanged});
  final VatChoice value;
  final int total;
  final ValueChanged<VatChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), usual = state.profile.vatRate;
    final vat = value.resolve(total, usual, state.currency);
    final rate = value.mode == VatMode.otherRate;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('VAT', style: TextStyle(fontWeight: FontWeight.w700)),
      Wrap(spacing: 6, children: [
        for (final (mode, label) in [
          (VatMode.usual, '${rateText(usual)}%'),
          (VatMode.none, 'No VAT'),
          (VatMode.otherRate, 'Other rate'),
          (VatMode.otherAmount, 'Other amount'),
        ])
          ChoiceChip(
            label: Text(label),
            selected: value.mode == mode,
            onSelected: (_) => onChanged(VatChoice(mode)),
          ),
      ]),
      if (rate || value.mode == VatMode.otherAmount)
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: TextFormField(
            key: ValueKey(value.mode),
            initialValue: value.text,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: rate ? 'VAT rate' : 'VAT amount',
              suffixText: rate ? '%' : null,
              prefixText: rate ? null : state.currency.symbol,
            ),
            onChanged: (t) => onChanged(VatChoice(value.mode, t)),
          ),
        ),
      if (value.mode != VatMode.none)
        Text(
          vat == null
              ? (rate
                  ? 'Enter a percentage, such as 8.'
                  : 'Enter an amount up to the total.')
              : 'Includes ${state.money(vat.amount)} VAT',
          style: TextStyle(color: context.colors.muted),
        ),
    ]);
  }
}

/// A supplier or customer name, with earlier names suggested while typing.
class PartyField extends StatefulWidget {
  const PartyField(
      {super.key,
      required this.controller,
      required this.kind,
      required this.label,
      required this.hint});
  final TextEditingController controller;
  final PartyKind kind;
  final String label;
  final String hint;

  @override
  State<PartyField> createState() => _PartyFieldState();
}

class _PartyFieldState extends State<PartyField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final names = [
      for (final p in AppScope.of(context).ledger.parties)
        if (p.kind == widget.kind) p.name
    ];
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final typed = value.text.trim().toLowerCase();
        // A name typed in full needs no suggestion covering the next field.
        if (names.any((n) => n.toLowerCase() == typed)) return const [];
        return names.where((n) => n.toLowerCase().contains(typed)).take(4);
      },
      fieldViewBuilder: (_, controller, focus, _) => TextField(
        controller: controller,
        focusNode: focus,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
            labelText: widget.label, hintText: widget.hint, counterText: ''),
      ),
      optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
      optionsViewBuilder: (_, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final o in options)
                ListTile(title: Text(o), onTap: () => onSelected(o)),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'theme.dart';

/// Picks the colours of the open profile. A tap applies them at once.
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), profile = state.profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Theme')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Text(
            'For ${profile.name} only. Give each profile its own colours, so you can see which one is open.',
            style: TextStyle(color: context.colors.muted)),
        const SizedBox(height: 16),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: 104 + MediaQuery.textScalerOf(context).scale(24),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12),
          children: [
            for (final MapEntry(:key, value: (name, colors)) in appThemes.entries)
              Semantics(
                button: true,
                selected: profile.theme == key,
                label: name,
                excludeSemantics: true,
                onTap: () => state.setTheme(key),
                child: _Sample(
                  name: name,
                  colors: colors,
                  selected: profile.theme == key,
                  onTap: () => state.setTheme(key),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

/// A small picture of the Budget screen.
class _Sample extends StatelessWidget {
  const _Sample(
      {required this.name,
      required this.colors,
      required this.selected,
      required this.onTap});
  final String name;
  final AppColors colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: colors.background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: selected ? context.colors.ink : context.colors.line,
              width: selected ? 3 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Container(
                color: colors.hero,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: colors.ink, fontWeight: FontWeight.w800)),
                  ),
                  if (selected) Icon(Icons.check, color: colors.ink),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(spacing: 6, children: [
                for (final i in const [2, 4, 5])
                  Expanded(
                    child: Container(
                      height: 36,
                      decoration: BoxDecoration(
                          color: colors.strong(i),
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(8)),
                  child: Icon(Icons.add, color: colors.onPrimary, size: 20),
                ),
              ]),
            ),
          ]),
        ),
      );
}

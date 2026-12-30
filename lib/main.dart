import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/models.dart';
import 'data/database.dart';
import 'state/app_lock.dart';
import 'state/app_state.dart';
import 'state/device_auth.dart';
import 'ui/common.dart';
import 'ui/home_shell.dart';
import 'ui/lock_screens.dart';
import 'ui/profile_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.open();
  final state = AppState(db), lock = AppLock(db, DeviceAuth());
  await state.load();
  await lock.load();
  runApp(BudgetApp(state: state, lock: lock));
}

/// Hides the app's contents in the phone's list of recent apps.
const _privacyChannel = MethodChannel('budget_app/privacy');

class BudgetApp extends StatefulWidget {
  const BudgetApp({super.key, required this.state, required this.lock});
  final AppState state;
  final AppLock lock;

  @override
  State<BudgetApp> createState() => _BudgetAppState();
}

class _BudgetAppState extends State<BudgetApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _lifecycle;
  late bool _startLocked = widget.lock.locked;
  Route<void>? _lockRoute;
  bool _covered = false;
  bool? _private;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _onHide, onResume: _onResume);
    widget.lock.addListener(_syncPrivacy);
    _syncPrivacy();
  }

  @override
  void dispose() {
    widget.lock.removeListener(_syncPrivacy);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _syncPrivacy() async {
    if (_private == widget.lock.enabled) return;
    _private = widget.lock.enabled;
    try {
      await _privacyChannel.invokeMethod<void>('hideInRecents', _private);
    } on MissingPluginException {
      // Only Android has this list, so tests and other systems do nothing.
    }
  }

  void _onHide() {
    widget.lock.left();
    // Keeps the last screen from showing for a moment on return.
    if (widget.lock.enabled) setState(() => _covered = true);
  }

  void _onResume() {
    widget.state.refreshDate();
    if (!widget.lock.locked) widget.lock.returned();
    if (widget.lock.locked && !_startLocked && _lockRoute == null) {
      // On top of everything, so that a half-filled form is still there after.
      final route = PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => LockScreen(onUnlocked: _unlock),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );
      _lockRoute = route;
      _navigator.currentState!.push(route);
    }
    if (_covered) setState(() => _covered = false);
  }

  void _unlock() {
    widget.lock.unlock();
    if (_lockRoute case final route?) {
      _navigator.currentState!.removeRoute(route);
      _lockRoute = null;
    }
    setState(() => _startLocked = false);
  }

  @override
  Widget build(BuildContext context) => LockScope(
        lock: widget.lock,
        child: AppScope(
          state: widget.state,
          child: Builder(builder: (context) {
            final state = AppScope.of(context);
            final theme = state.hasProfile ? state.profile.theme : defaultTheme;
            return MaterialApp(
            title: 'Budget Cooler',
            theme: buildTheme(theme),
            navigatorKey: _navigator,
            builder: (context, child) => AnnotatedRegion(
              value: overlayStyle(context.colors),
              child: Stack(fit: StackFit.expand, children: [
              child!,
              if (_covered) ColoredBox(color: context.colors.background),
            ])),
            home: _startLocked
                ? LockScreen(onUnlocked: _unlock)
                : Builder(
                    builder: (context) => AppScope.of(context).hasProfile
                        ? const HomeShell()
                        : const ProfileForm(firstRun: true),
                  ),
            );
          }),
        ),
      );
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_lock.dart';
import 'common.dart';
import 'theme.dart';

class LockScope extends InheritedNotifier<AppLock> {
  const LockScope({super.key, required AppLock lock, required super.child})
      : super(notifier: lock);

  static AppLock of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LockScope>()!.notifier!;

  static AppLock read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LockScope>()!.notifier!;
}

/// Number keys that hand over a PIN once all its digits are typed.
class PinPad extends StatefulWidget {
  const PinPad(
      {super.key,
      required this.title,
      required this.onPin,
      this.note,
      this.onFingerprint});
  final String title;
  final String? note;

  /// Returns what to tell the user when the PIN is not accepted.
  final Future<String?> Function(String pin) onPin;
  final VoidCallback? onFingerprint;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _typed = '';
  String? _error;
  bool _checking = false;

  Future<void> _type(String digit) async {
    if (_checking || _typed.length == pinLength) return;
    setState(() {
      _typed += digit;
      _error = null;
    });
    if (_typed.length < pinLength) return;
    _checking = true;
    final error = await widget.onPin(_typed);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _typed = '';
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget digit(String d) => TextButton(
          onPressed: () => _type(d),
          child: Text(d,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w600, color: context.colors.ink)),
        );
    final message = _error ?? widget.note;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            Semantics(
              label: '${_typed.length} of $pinLength digits typed',
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < pinLength; i++)
                  Container(
                    width: 18,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _typed.length ? context.colors.ink : null,
                      border: Border.all(color: context.colors.ink, width: 2),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Semantics(
                liveRegion: true,
                child: Text(message ?? '',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: _error == null ? context.colors.muted : context.colors.danger,
                        fontWeight: _error == null ? null : FontWeight.w600)),
              ),
            ),
            GridView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3, mainAxisExtent: 68),
              children: [
                for (var d = 1; d <= 9; d++) digit('$d'),
                widget.onFingerprint == null
                    ? const SizedBox()
                    : IconButton(
                        tooltip: 'Use fingerprint',
                        color: context.colors.ink,
                        iconSize: 34,
                        onPressed: widget.onFingerprint,
                        icon: const Icon(Icons.fingerprint)),
                digit('0'),
                IconButton(
                    tooltip: 'Delete digit',
                    color: context.colors.ink,
                    iconSize: 26,
                    onPressed: () => setState(() {
                          if (!_checking && _typed.isNotEmpty) {
                            _typed = _typed.substring(0, _typed.length - 1);
                          }
                        }),
                    icon: const Icon(Icons.backspace_outlined)),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

/// Checks the PIN and explains a refusal.
Future<String?> _refusal(AppLock lock, String pin) async {
  if (await lock.checkPin(pin)) return null;
  final wait = lock.wait;
  if (wait == Duration.zero) return 'That PIN is not right. Try again.';
  final seconds = (wait.inMilliseconds / 1000).ceil();
  return 'Too many wrong tries. Wait '
      '${seconds < 60 ? '$seconds seconds' : '${(seconds / 60).ceil()} min'}, then try again.';
}

/// Covers the app until the user proves who they are.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fingerprint());
  }

  Future<void> _fingerprint() async {
    if (!mounted || _asking) return;
    final lock = LockScope.read(context);
    _asking = true;
    final passed = await lock.checkBiometric();
    _asking = false;
    if (passed && mounted) widget.onUnlocked();
  }

  Future<void> _forgot() async {
    final lock = LockScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (!await lock.device.hasScreenLock()) {
      return showMessage(messenger,
          'Set a screen lock in your phone\'s settings first. You can then use it to reset this PIN.');
    }
    if (!await lock.checkScreenLock() || !mounted) return;
    widget.onUnlocked();
    unawaited(navigator
        .push(MaterialPageRoute<void>(builder: (_) => const SetPinScreen())));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        // Going back from here leaves the app.
        onPopInvokedWithResult: (_, _) => SystemNavigator.pop(),
        child: Scaffold(
          body: SafeArea(
            child: Column(children: [
              Expanded(
                child: PinPad(
                  title: 'Enter your PIN',
                  onFingerprint:
                      LockScope.of(context).biometric ? _fingerprint : null,
                  onPin: (pin) async {
                    final refusal = await _refusal(LockScope.read(context), pin);
                    if (refusal == null && mounted) widget.onUnlocked();
                    return refusal;
                  },
                ),
              ),
              TextButton(onPressed: _forgot, child: const Text('Forgot your PIN?')),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      );
}

/// Chooses a new PIN, typed twice.
class SetPinScreen extends StatefulWidget {
  const SetPinScreen({super.key});

  @override
  State<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<SetPinScreen> {
  String? _first;

  Future<String?> _onPin(String pin) async {
    if (_first == null) {
      setState(() => _first = pin);
      return null;
    }
    if (_first != pin) {
      setState(() => _first = null);
      return 'The two PINs were different. Choose one again.';
    }
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    await LockScope.read(context).setPin(pin);
    navigator.pop();
    showMessage(messenger, 'PIN saved.');
    return null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New PIN')),
        body: SafeArea(
          child: PinPad(
            title: _first == null
                ? 'Choose $pinLength digits'
                : 'Type the same PIN again',
            onPin: _onPin,
          ),
        ),
      );
}

/// Asks for the current PIN. Closes with true when it is right.
class _ConfirmPinScreen extends StatelessWidget {
  const _ConfirmPinScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Current PIN')),
        body: SafeArea(
          child: PinPad(
            title: 'Enter your current PIN',
            onPin: (pin) async {
              final navigator = Navigator.of(context);
              final refusal = await _refusal(LockScope.read(context), pin);
              if (refusal == null) navigator.pop(true);
              return refusal;
            },
          ),
        ),
      );
}

/// Turns the lock on or off, and chooses how it opens.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  bool _hasBiometric = false;
  bool _hasScreenLock = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Someone may add a fingerprint in the phone's settings and come back.
    _lifecycle = AppLifecycleListener(onResume: _look);
    _look();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final device = LockScope.read(context).device;
    final biometric = await device.hasBiometric();
    final screenLock = await device.hasScreenLock();
    if (mounted) {
      setState(() {
        _hasBiometric = biometric;
        _hasScreenLock = screenLock;
      });
    }
  }

  Future<bool> _confirmed() async =>
      await openScreen<bool>(context, const _ConfirmPinScreen()) == true;

  Future<void> _toggle(bool on) async {
    final lock = LockScope.read(context);
    if (on) {
      await openScreen<void>(context, const SetPinScreen());
    } else if (await _confirmed()) {
      await lock.turnOff();
    }
  }

  Future<void> _changePin() async {
    if (await _confirmed() && mounted) {
      await openScreen<void>(context, const SetPinScreen());
    }
  }

  Future<void> _toggleFingerprint(bool on) async {
    final lock = LockScope.read(context);
    if (on &&
        !await lock.device
            .confirm('Use your fingerprint for Budget', biometricOnly: true)) {
      return;
    }
    await lock.setBiometric(on);
  }

  @override
  Widget build(BuildContext context) {
    final lock = LockScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lock with a PIN'),
          subtitle: const Text(
              'Asked when you open the app, and after a minute away from it.'),
          value: lock.enabled,
          onChanged: _toggle,
        ),
        if (lock.enabled) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Unlock with fingerprint'),
            subtitle: Text(_hasBiometric
                ? 'Your PIN still works too.'
                : 'Add a fingerprint in your phone\'s settings to use this.'),
            value: lock.biometric,
            onChanged:
                _hasBiometric || lock.biometric ? _toggleFingerprint : null,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Change PIN'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _changePin,
          ),
        ],
        const SizedBox(height: 12),
        Text(
          _hasScreenLock
              ? 'If you forget the PIN, you can reset it with your phone\'s own '
                  'screen lock. Anyone who can unlock your phone can do the same.'
              : 'Your phone has no screen lock. Set one in the phone\'s settings, '
                  'because it is the only way to reset a forgotten PIN.',
          style: TextStyle(color: context.colors.muted),
        ),
      ]),
    );
  }
}

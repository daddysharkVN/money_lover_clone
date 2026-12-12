import 'package:flutter/material.dart';
import '../services/app_lock_service.dart';
import '../services/icloud_sync_service.dart';

class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final AppLockService _lockService = AppLockService();
  bool _isLocked = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _checkInitialLock() async {
    final enabled = await _lockService.isLockEnabled();
    if (!enabled) {
      setState(() {
        _isLocked = false;
        _checking = false;
      });
      return;
    }

    setState(() {
      _isLocked = true;
      _checking = false;
    });
    await _triggerUnlock();
  }

  Future<void> _triggerUnlock() async {
    final passed = await _lockService.authenticate();
    if (passed && mounted) {
      setState(() => _isLocked = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      ICloudSyncService().uploadDatabase();
      final enabled = await _lockService.isLockEnabled();
      if (enabled && mounted) {
        setState(() => _isLocked = true);
      }
    } else if (state == AppLifecycleState.resumed && _isLocked) {
      await _triggerUnlock();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        backgroundColor: Color(0xFF2DB84C),
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    if (_isLocked) {
      return Scaffold(
        backgroundColor: const Color(0xFF2DB84C),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 72, color: Colors.white),
              const SizedBox(height: 16),
              const Text(
                'Money Lover Locked',
                style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF2DB84C),
                ),
                onPressed: _triggerUnlock,
                icon: const Icon(Icons.fingerprint),
                label: const Text('Unlock with Face ID / Touch ID'),
              ),
            ],
          ),
        ),
      );
    }

    return widget.child;
  }
}


import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/patient/providers/auth_provider.dart';

/// AuthGate checks if a user is authenticated and routes accordingly.
class AuthGate extends ConsumerStatefulWidget {
  final Widget child;
  final Widget? fallback;

  const AuthGate({Key? key, required this.child, this.fallback}) : super(key: key);

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    // Defer calling checkAuthStatus until after the first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_initialized) {
        _initialized = true;
        ref.read(authProvider.notifier).checkAuthStatus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    if (authState.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (authState.isAuthenticated) {
      return widget.child;
    } else {
      return widget.fallback ?? const Center(child: Text('Not authenticated'));
    }
  }
}

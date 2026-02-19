import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/patient/providers/auth_provider.dart';

/// AuthGate checks if a user is authenticated and routes accordingly.
class AuthGate extends ConsumerWidget {
  final Widget child;
  final Widget? fallback;

  const AuthGate({Key? key, required this.child, this.fallback}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    if (authState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (authState.isAuthenticated) {
      return child;
    } else {
      return fallback ?? const Center(child: Text('Not authenticated'));
    }
  }
}

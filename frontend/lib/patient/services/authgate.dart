import 'package:flutter/material.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

/// AuthGate checks if a user is authenticated and routes accordingly.
class AuthGate extends StatefulWidget {
  final Widget child;
  final Widget? fallback;

  const AuthGate({Key? key, required this.child, this.fallback}) : super(key: key);

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool? _isAuthenticated;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    final token = await TokenStorage.getToken();
    setState(() {
      _isAuthenticated = token != null && token.isNotEmpty;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isAuthenticated == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_isAuthenticated!) {
      return widget.child;
    } else {
      return widget.fallback ?? const Center(child: Text('Not authenticated'));
    }
  }
}

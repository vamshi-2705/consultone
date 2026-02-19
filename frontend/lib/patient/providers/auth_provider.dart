import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier, StateNotifierProvider;
import 'package:frontend/patient/services/auth_service.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'package:frontend/patient/services/firebase_service.dart';

class AuthState {
  final bool isLoading;
  final bool isAuthenticated;
  final String? role; // doc ya patient
  final String? error;

  AuthState({
    this.isLoading = false,
    this.isAuthenticated = false,
    this.role,
    this.error,
  });

  AuthState copyWith({
    bool? isLoading,
    bool? isAuthenticated,
    String? role,
    String? error,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      role: role ?? this.role,
      error: error, 
    );
  }
}


final authServiceProvider = Provider<AuthService>((ref) => AuthService());

class AuthController extends StateNotifier<AuthState> {
  final AuthService _authService;

  AuthController(this._authService) : super(AuthState());

  Future<void> checkAuthStatus() async {
    state = state.copyWith(isLoading: true);
    
    try {
      // Add timeout to prevent infinite loading
      final token = await TokenStorage.getToken().timeout(
        const Duration(seconds: 5),
        onTimeout: () => null,
      );
      final role = await TokenStorage.getUserRole().timeout(
        const Duration(seconds: 5),
        onTimeout: () => null,
      );

      if (token != null && token.isNotEmpty) {
        state = AuthState(isAuthenticated: true, role: role, isLoading: false);
      } else {
        state = AuthState(isAuthenticated: false, isLoading: false);
      }
    } catch (e) {
      // If storage fails, assume not authenticated
      print('Auth check error: $e');
      state = AuthState(isAuthenticated: false, isLoading: false);
    }
  }

  Future<void> login(String email, String password, bool isDoctor) async {
    state = state.copyWith(isLoading: true, error: null);
    final error = await _authService.login(
      email: email, 
      password: password, 
      isDoctor: isDoctor
    );

    if (error == null) {
      state = AuthState(
        isAuthenticated: true, 
        role: isDoctor ? 'doctor' : 'patient',
        isLoading: false
      );
      
      // Save FCM token to backend after successful login
      try {
        await FirebaseService.saveFCMTokentobackend();
      } catch (e) {
        print('Error saving FCM token after login: $e');
      }
    } else {
      state = state.copyWith(isLoading: false, error: error);
    }
  }
  Future<bool> signUp(Map<String,dynamic> data, bool isDoctor) async {
    state = state.copyWith(isLoading: true, error: null);
    final error = await _authService.signUp(data: data, isDoctor: isDoctor);

    if (error == null) {
      // For doctors: signup successful but they need to login (no token returned)
      // For patients: signup returns token, so set authenticated
      if (isDoctor) {
        // Doctor signup successful but no auto-login
        state = state.copyWith(isLoading: false);
        // Don't set isAuthenticated or try to save FCM token
        // Doctor must login separately
        return true;
      } else {
        // Patient signup returns token, so authenticate them
        state = AuthState(
          isAuthenticated: true, 
          role: 'patient',
          isLoading: false
        );
        
        // Save FCM token to backend after successful patient signup
        try {
          await FirebaseService.saveFCMTokentobackend();
        } catch (e) {
          print('Error saving FCM token after patient signup: $e');
        }
        
        return true;
      }
    } else {
      state = state.copyWith(isLoading: false, error: error);
      return false;
    }
  }

  Future<void> logout() async {
    await _authService.logout();
    state = AuthState(isAuthenticated: false);
  }
}


final authProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  final authService = ref.watch(authServiceProvider);
  return AuthController(authService);
});

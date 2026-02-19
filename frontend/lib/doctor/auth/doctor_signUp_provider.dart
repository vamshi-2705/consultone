import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/doctor/auth/doctor_signUp_model.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

final doctorAuthProvider = NotifierProvider<DoctorAuthNotifier, bool>(() {
  return DoctorAuthNotifier();
});

class DoctorAuthNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  Future<Map<String, dynamic>> signupDoctor(DoctorSignupModel model) async {
    state = true; // loading

    try {
      final response = await ApiService().post(
        "/doctor/signup",
        model.toJson(),
      );

      state = false;

      if (response["success"] == true) {
        // Save token and role if provided
        if (response["token"] != null) {
          await TokenStorage.saveToken(response["token"]);
          await TokenStorage.saveUserRole("doctor");
        }
        return {
          "success": true,
          "message": response["message"] ?? "Account created successfully!"
        };
      }
      return {
        "success": false,
        "message": response["message"] ?? "Signup failed. Please try again."
      };
    } catch (e) {
      state = false;
      String errorMessage = "An error occurred. Please try again.";
      
      if (e.toString().contains('timeout')) {
        errorMessage = "Connection timeout. Please check your internet.";
      } else if (e.toString().contains('Exception:')) {
        errorMessage = e.toString().replaceAll('Exception:', '').trim();
      }
      
      return {"success": false, "message": errorMessage};
    }
  }

  Future<Map<String, dynamic>> loginDoctor(String email, String password) async {
    state = true; // loading

    try {
      final response = await ApiService().post(
        "/doctor/login",
        {
          "email": email,
          "password": password,
          "role": "doctor"
        },
      );

      state = false;

      if (response["success"] == true) {
        // Save token and role
        if (response["token"] != null) {
          await TokenStorage.saveToken(response["token"]);
          await TokenStorage.saveUserRole("doctor");
        }
        return {
          "success": true,
          "message": response["message"] ?? "Login successful!"
        };
      }
      return {
        "success": false,
        "message": response["message"] ?? "Invalid credentials"
      };
    } catch (e) {
      state = false;
      String errorMessage = "An error occurred. Please try again.";
      
      if (e.toString().contains('timeout')) {
        errorMessage = "Connection timeout. Please check your internet.";
      } else if (e.toString().contains('Exception:')) {
        errorMessage = e.toString().replaceAll('Exception:', '').trim();
      }
      
      return {"success": false, "message": errorMessage};
    }
  }
}

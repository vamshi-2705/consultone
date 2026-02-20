class DoctorSignupModel {
  final String name;
  final String email;
  final String password;
  final String phone;
  final String licenceId;  // Changed from licenseNumber
  final String speciality;
  final double fees;  // Changed to double (number)
  final String availTime;  // Combined availability time

  DoctorSignupModel({
    required this.name,
    required this.email,
    required this.password,
    required this.phone,
    required this.licenceId,
    required this.speciality,
    required this.fees,
    required this.availTime,
  });

  Map<String, dynamic> toJson() {
    return {
      "name": name,
      "email": email,
      "password": password,
      "phone": phone,
      "licenceId": licenceId,
      "speciality": speciality,
      "fees": fees,  // Now a number
      "availTime": availTime,  // Combined time
    };
  }
}

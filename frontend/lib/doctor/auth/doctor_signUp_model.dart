class DoctorSignupModel {
  final String name;
  final String email;
  final String password;
  final String phone;
  final String licenseNumber;
  final String speciality;
  final String fees;
  final String startTime;
  final String endTime;

  DoctorSignupModel({
    required this.name,
    required this.email,
    required this.password,
    required this.phone,
    required this.licenseNumber,
    required this.speciality,
    required this.fees,
    required this.startTime,
    required this.endTime,
  });

  Map<String, dynamic> toJson() {
    return {
      "name": name,
      "email": email,
      "password": password,
      "phone": phone,
      "licenseNumber": licenseNumber,
      "speciality": speciality,
      "fees": fees,
      "startTime": startTime,
      "endTime": endTime,
      "role": "doctor"
    };
  }
}

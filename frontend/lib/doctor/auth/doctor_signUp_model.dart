class DoctorSignupModel {
  final String name;
  final String email;
  final String password;
  final String phone;
  final String licenceId;
  final String speciality;
  final String experience;
  final double fees;
  final String availTime;

  DoctorSignupModel({
    required this.name,
    required this.email,
    required this.password,
    required this.phone,
    required this.licenceId,
    required this.speciality,
    required this.experience,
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
      "experience": experience,
      "fees": fees,
      "availTime": availTime,
    };
  }
}

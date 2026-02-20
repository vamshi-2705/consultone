import 'package:dio/dio.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'package:url_launcher/url_launcher.dart';

class VideoCallApi {
  // Update this to your deployed backend URL or emulator
  static const String baseUrl = 'http://10.0.2.2:5000/patient'; 

  static Future<void> requestVideoCall(String doctorId, String consultationId) async {
    final token = await TokenStorage.getToken();
    if (token == null) {
      throw Exception('Patient not authenticated');
    }

    try {
      final dio = Dio();
      final response = await dio.post(
        '$baseUrl/request-video-call',
        data: {
          'doctorId': doctorId,
          'consultationId': consultationId,
        },
        options: Options(
          headers: {'auth-token': token},
        ),
      );

      if (response.statusCode == 200 && response.data['meetLink'] != null) {
        final meetLink = response.data['meetLink'];
        final Uri url = Uri.parse(meetLink);
        
        // Launch Google Meet for the Patient
        if (await canLaunchUrl(url)) {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } else {
          throw Exception('Could not launch Google Meet');
        }
      } else {
         throw Exception('Failed to get meet link');
      }
    } on DioException catch (e) {
      throw Exception('Failed to request video call: ${e.response?.data['error'] ?? e.message}');
    }
  }
}

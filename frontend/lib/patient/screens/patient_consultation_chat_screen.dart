import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shown after patient submits consultation form. Placeholder for chat between doctor and patient.
/// [consultationId] is the created consultation id; can be used to fetch messages or status later.
class PatientConsultationChatScreen extends StatelessWidget {
  final String consultationId;
  final String doctorName;
  final String doctorSpeciality;
  final bool isEmergency;

  const PatientConsultationChatScreen({
    super.key,
    required this.consultationId,
    required this.doctorName,
    required this.doctorSpeciality,
    required this.isEmergency,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = const Color(0xFF1D1F8C);
    final darkBg = const Color(0xFF0F0024);
    final surface = const Color(0xFF1A0F32);
    final kEmergency = const Color(0xFFFF4C6A);
    final kNormal = const Color(0xFF00D4AA);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: primaryColor,
        title: Text(
          'Chat with Doctor',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600, color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Doctor header card
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: primaryColor,
                    child: Text(
                      doctorName.isNotEmpty ? doctorName[0].toUpperCase() : 'D',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doctorName,
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          doctorSpeciality,
                          style: GoogleFonts.manrope(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: (isEmergency ? kEmergency : kNormal).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isEmergency ? kEmergency : kNormal),
                    ),
                    child: Text(
                      isEmergency ? 'Emergency' : 'Normal',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isEmergency ? kEmergency : kNormal,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Success message
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: kNormal.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kNormal.withOpacity(0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: kNormal, size: 40),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Consultation submitted',
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your form has been sent to the doctor. You can track the response here.',
                            style: GoogleFonts.manrope(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Chat placeholder
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white12),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.chat_bubble_outline, size: 56, color: Colors.white24),
                      const SizedBox(height: 12),
                      Text(
                        'Chat with doctor',
                        style: GoogleFonts.poppins(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'When the doctor responds, you’ll see it here.',
                        style: GoogleFonts.manrope(color: Colors.white38, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

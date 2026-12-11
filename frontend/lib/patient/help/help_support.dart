import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';

class PatientHelpSupport extends StatelessWidget {
  final bool embedded;
  const PatientHelpSupport({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: embedded
          ? null
          : AppBar(
              title: Text('Help & Support', style: GoogleFonts.poppins()),
            ),
      backgroundColor: AppColors.bgPrimary,
      body: SingleChildScrollView(
        child: ConsultMaxWidthContainer(
          maxWidth: 900,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Frequently Asked Questions',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              const _FaqCard(
                question: 'How do I join a video consultation?',
                answer:
                    'When your doctor initiates a video call you will receive a push notification with a Meet link. Tap Join to open Google Meet.',
              ),
              const _FaqCard(
                question: 'How do I book an appointment?',
                answer:
                    'From the doctor directory choose an available clinician and confirm the booking. You will receive confirmation via the app.',
              ),
              const _FaqCard(
                question: 'What if I do not receive notifications?',
                answer:
                    'Ensure notifications are enabled for the app in Android/iOS settings and you are logged in on a single device.',
              ),
              const _FaqCard(
                question: 'How are consultations charged?',
                answer:
                    'Fees are shown on the doctor directory. If a doctor offers free community consultations their fee is listed as FREE.',
              ),
              const SizedBox(height: 18),
              Text(
                'Still need help?',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ConsultCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.email,
                            color: AppColors.brandPrimary, size: 18),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'utkarsh.240101060@iiitbh.ac.in',
                            style: GoogleFonts.manrope(
                                color: AppColors.textPrimary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.phone,
                            color: AppColors.brandPrimary, size: 18),
                        const SizedBox(width: 12),
                        Text(
                          '+91-XXXX-XXX-123',
                          style:
                              GoogleFonts.manrope(color: AppColors.textPrimary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'We typically respond within 24 hours.',
                      style: GoogleFonts.manrope(
                          color: AppColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _FeedbackForm(),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'Thank you for using ConsultOne.',
                  style: GoogleFonts.manrope(color: AppColors.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FaqCard extends StatelessWidget {
  const _FaqCard({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ConsultCard(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          collapsedBackgroundColor: Colors.transparent,
          backgroundColor: Colors.transparent,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          title: Text(
            question,
            style: GoogleFonts.manrope(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                answer,
                style: GoogleFonts.manrope(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackForm extends StatefulWidget {
  @override
  State<_FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends State<_FeedbackForm> {
  int _rating = 5;
  final TextEditingController _commentsCtrl = TextEditingController();

  @override
  void dispose() {
    _commentsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConsultCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Send Feedback',
            style: GoogleFonts.poppins(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'How was your experience?',
            style: GoogleFonts.manrope(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: List.generate(5, (i) {
              final idx = i + 1;
              return IconButton(
                onPressed: () => setState(() => _rating = idx),
                icon: Icon(
                  idx <= _rating ? Icons.star : Icons.star_border,
                  color: AppColors.statusWarning,
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _commentsCtrl,
            maxLines: 4,
            style: GoogleFonts.manrope(color: AppColors.textPrimary),
            decoration: const InputDecoration(
              hintText: 'Optional comments',
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                ConsultToast.show(context, 'Feedback recorded locally — thank you!',
                    isSuccess: true);
              },
              child: const Text('Submit Feedback'),
            ),
          ),
        ],
      ),
    );
  }
}

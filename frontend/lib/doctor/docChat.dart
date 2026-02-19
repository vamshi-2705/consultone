import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ── Colour palette 
const Color kBg = Color(0xFF03020F);          // very deep navy-black
const Color kSurface = Color(0xFF080826);      // slightly lighter surface
const Color kAccent = Color(0xFF1D1F8C);
const Color kAccentBright = Color(0xFF3D40CC);
const Color kCardBg = Color(0x1A1D1F8C);      // 10 % opacity – darker cards
const Color kCardBorder = Color(0x331D1F8C);  // 20 % opacity border
const Color kEmergency = Color(0xFFFF4C6A);
const Color kNormal = Color(0xFF00D4AA);
const Color kWhite = Colors.white;


// ── Responsive helpers
extension _Resp on BuildContext {
  double get sw => MediaQuery.of(this).size.width;
  double get sh => MediaQuery.of(this).size.height;
  double sp(double base) => base * (sw / 390).clamp(0.82, 1.22);
}

class DocResponseScreen extends StatefulWidget {
  const DocResponseScreen({super.key});

  @override
  State<DocResponseScreen> createState() => _DocResponseScreenState();
}

class _DocResponseScreenState extends State<DocResponseScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              context.sp(20), context.sp(20),
              context.sp(20), context.sp(30)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              /// ── PAGE HEADER 
              Text(
                'Response',
                style: GoogleFonts.poppins(
                  fontSize: context.sp(30),
                  fontWeight: FontWeight.w700,
                  color: kWhite,
                ),
              ),
              SizedBox(height: context.sp(6)),

              Text(
                'PATIENT FORM',
                style: GoogleFonts.oswald(
                  fontSize: context.sp(11),
                  letterSpacing: 2.5,
                  color: kAccentBright.withOpacity(0.75),
                ),
              ),
              SizedBox(height: context.sp(4)),

              Text(
                'Review the patient form and send your response.',
                style: GoogleFonts.manrope(
                  fontSize: context.sp(12.5),
                  color: kWhite.withOpacity(0.45),
                ),
              ),

              SizedBox(height: context.sp(28)),

              /// ── PATIENT CARD
              _PatientCard(),

              SizedBox(height: context.sp(28)),

              /// ── RESPONSE CARD
              _ResponseCard(controller: _controller),
            ],
          ),
        ),
      ),
    );
  }
}

class _PatientCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.sp(18)),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0B38),
        borderRadius: BorderRadius.circular(context.sp(18)),
        border: Border.all(color: kCardBorder),
        boxShadow: [
          BoxShadow(
            color: kAccent.withOpacity(0.22),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          /// PF + Badge Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "PF-1024",
                style: GoogleFonts.oswald(
                  fontSize: context.sp(11),
                  letterSpacing: 1.5,
                  color: kWhite.withOpacity(0.35),
                ),
              ),
              _MiniBadge(
                icon: Icons.folder_copy_rounded,
                label: "Patient form",
              ),
            ],
          ),

          SizedBox(height: context.sp(12)),

          Text(
            "Alex Johnson",
            style: GoogleFonts.poppins(
              fontSize: context.sp(18),
              fontWeight: FontWeight.w600,
              color: kWhite,
            ),
          ),
          SizedBox(height: context.sp(4)),

          Text(
            "Age 32",
            style: GoogleFonts.manrope(
              fontSize: context.sp(12),
              color: kWhite.withOpacity(0.5),
            ),
          ),

          SizedBox(height: context.sp(14)),

          Row(
            children: [
              Icon(Icons.calendar_today_rounded,
                  size: context.sp(12),
                  color: kWhite.withOpacity(0.35)),
              SizedBox(width: context.sp(5)),
              Text(
                "19 Feb 2026",
                style: GoogleFonts.inter(
                  fontSize: context.sp(11.5),
                  color: kWhite.withOpacity(0.45),
                ),
              ),
              SizedBox(width: context.sp(14)),
              Icon(Icons.access_time_rounded,
                  size: context.sp(12),
                  color: kWhite.withOpacity(0.35)),
              SizedBox(width: context.sp(5)),
              Text(
                "05:45 PM",
                style: GoogleFonts.inter(
                  fontSize: context.sp(11.5),
                  color: kWhite.withOpacity(0.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResponseCard extends StatelessWidget {
  final TextEditingController controller;
  const _ResponseCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.sp(18)),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0B38),
        borderRadius: BorderRadius.circular(context.sp(18)),
        border: Border.all(color: kCardBorder),
        boxShadow: [
          BoxShadow(
            color: kAccent.withOpacity(0.22),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          Text(
            "Give response",
            style: GoogleFonts.poppins(
              fontSize: context.sp(16),
              fontWeight: FontWeight.w600,
              color: kWhite,
            ),
          ),
          SizedBox(height: context.sp(6)),

          Text(
            "Upload the prescription and write what the patient should do and avoid.",
            style: GoogleFonts.manrope(
              fontSize: context.sp(12),
              color: kWhite.withOpacity(0.45),
            ),
          ),

          SizedBox(height: context.sp(18)),

          /// Multiline Input
          Container(
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(context.sp(16)),
              border: Border.all(color: kCardBorder),
            ),
            child: TextField(
              controller: controller,
              maxLines: 5,
              style: GoogleFonts.manrope(
                color: kWhite,
                fontSize: context.sp(13),
              ),
              decoration: InputDecoration(
                hintText:
                    "Type your instructions here (what to do / what not to do)...",
                hintStyle: GoogleFonts.manrope(
                  color: kWhite.withOpacity(0.3),
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(context.sp(14)),
              ),
            ),
          ),

          SizedBox(height: context.sp(16)),

          /// Upload Button
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.symmetric(
                  horizontal: context.sp(16),
                  vertical: context.sp(12)),
              side: BorderSide(color: kCardBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            onPressed: () {},
            icon: Icon(Icons.attach_file_rounded,
                size: context.sp(16), color: kAccentBright),
            label: Text(
              "Upload prescription",
              style: GoogleFonts.manrope(
                fontSize: context.sp(12),
                color: kWhite,
              ),
            ),
          ),

          SizedBox(height: context.sp(24)),

          /// Submit Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(
                    vertical: context.sp(14)),
                backgroundColor: kAccentBright,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                elevation: 6,
              ),
              onPressed: () {},
              icon: const Icon(Icons.send_rounded),
              label: Text(
                "Give response",
                style: GoogleFonts.manrope(
                  fontSize: context.sp(14),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MiniBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: context.sp(10),
          vertical: context.sp(4)),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kCardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: context.sp(12),
              color: kNormal),
          SizedBox(width: context.sp(4)),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: context.sp(11),
              color: kWhite.withOpacity(0.75),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ── Colour palette (matched with docHistory) ────────────────────────────────
const Color kBg = Color(0xFF03020F);
const Color kSurface = Color(0xFF080826);
const Color kAccent = Color(0xFF1D1F8C);
const Color kAccentBright = Color(0xFF3D40CC);
const Color kCardBg = Color(0x1A1D1F8C);
const Color kCardBorder = Color(0x331D1F8C);
const Color kWhite = Colors.white;

// ── Responsive helpers (same pattern as docHistory) ─────────────────────────
extension _Resp on BuildContext {
  double get sw => MediaQuery.of(this).size.width;
  double get sh => MediaQuery.of(this).size.height;
  double sp(double base) => base * (sw / 390).clamp(0.82, 1.22);
}

// ── Mock model – replace with real backend payload ──────────────────────────
class PatientForm {
  final String id;
  final String name;
  final int age;
  final String createdDate;
  final String createdTime;

  const PatientForm({
    required this.id,
    required this.name,
    required this.age,
    required this.createdDate,
    required this.createdTime,
  });
}

Future<PatientForm> fetchPatientForm() async {
  // TODO: Replace this with an actual API call to your backend.
  await Future.delayed(const Duration(milliseconds: 600));
  return const PatientForm(
    id: 'PF-1024',
    name: 'Alex Johnson',
    age: 32,
    createdDate: '19 Feb 2026',
    createdTime: '05:45 PM',
  );
}

class Docchat extends StatefulWidget {
  const Docchat({super.key});

  @override
  State<Docchat> createState() => _DocchatState();
}

class _DocchatState extends State<Docchat> {
  late Future<PatientForm> _patientFuture;
  final TextEditingController _responseController = TextEditingController();
  PlatformFile? _selectedFile;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _patientFuture = fetchPatientForm();
  }

  @override
  void dispose() {
    _responseController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );

    if (result != null && result.files.isNotEmpty) {
      setState(() {
        _selectedFile = result.files.first;
      });
    }
  }

  Future<void> _sendResponse(PatientForm form) async {
    if (_responseController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please write some instructions.')),
      );
      return;
    }

    setState(() => _isSending = true);

    try {
      // TODO: Call backend API here to upload _selectedFile and
      // send the response text for this patient form.
      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Response sent to patient.')),
      );
      _responseController.clear();
      setState(() => _selectedFile = null);
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: CustomScrollView(
        slivers: [
          const _ChatSliverAppBar(),
          SliverToBoxAdapter(
            child: FutureBuilder<PatientForm>(
              future: _patientFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return SizedBox(
                    height: context.sh * 0.6,
                    child: const Center(
                      child: CircularProgressIndicator(),
                    ),
                  );
                }

                if (snapshot.hasError || !snapshot.hasData) {
                  return Padding(
                    padding: EdgeInsets.all(context.sp(20)),
                    child: Center(
                      child: Text(
                        'Unable to load patient details.',
                        style: GoogleFonts.manrope(
                          fontSize: context.sp(14),
                          color: kWhite.withOpacity(0.7),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                }

                final form = snapshot.data!;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.sp(16),
                    context.sp(12),
                    context.sp(16),
                    context.sp(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PatientCard(form: form),
                      SizedBox(height: context.sp(18)),
                      _ResponseCard(
                        controller: _responseController,
                        selectedFile: _selectedFile,
                        isSending: _isSending,
                        onPickFile: _pickFile,
                        onSend: () => _sendResponse(form),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sliver App Bar (styled like history) ────────────────────────────────────
class _ChatSliverAppBar extends StatelessWidget {
  const _ChatSliverAppBar();

  @override
  Widget build(BuildContext context) {
    final double expandedH = (context.sh * 0.23).clamp(170.0, 220.0);

    return SliverAppBar(
      backgroundColor: kBg,
      expandedHeight: expandedH,
      floating: false,
      pinned: true,
      elevation: 8,
      shadowColor: kAccent.withOpacity(0.6),
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        // Small title that appears only when the bar is collapsed
        titlePadding: EdgeInsetsDirectional.only(start: 72, bottom: 16),
        title: Text(
          'Response',
          style: GoogleFonts.poppins(
            fontSize: context.sp(18),
            fontWeight: FontWeight.w600,
            color: kWhite,
          ),
        ),
        background: const _ChatHeader(),
      ),
    );
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF07062A), kBg],
        ),
      ),
      padding: EdgeInsets.only(
        top: top + 14,
        left: context.sp(22),
        right: context.sp(22),
        bottom: context.sp(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'PATIENT FORM',
                style: GoogleFonts.oswald(
                  fontSize: context.sp(10.5),
                  letterSpacing: 2.8,
                  color: kAccentBright.withOpacity(0.75),
                  fontWeight: FontWeight.w500,
                ),
              ),
              Icon(
                Icons.description_rounded,
                size: context.sp(18),
                color: kAccentBright,
              ),
            ],
          ),
          SizedBox(height: context.sp(10)),
          // Big "Response" heading when expanded
          Text(
            'Response',
            style: GoogleFonts.poppins(
              fontSize: context.sp(32),
              fontWeight: FontWeight.w700,
              color: kWhite,
              height: 1.05,
            ),
          ),
          SizedBox(height: context.sp(4)),
          Text(
            'Review the patient form and send your response.',
            style: GoogleFonts.manrope(
              fontSize: context.sp(12.5),
              color: kWhite.withOpacity(0.45),
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Patient details card ────────────────────────────────────────────────────
class _PatientCard extends StatelessWidget {
  const _PatientCard({required this.form});

  final PatientForm form;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF08072B),
        borderRadius: BorderRadius.circular(context.sp(18)),
        border: Border.all(color: kCardBorder, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: kAccent.withOpacity(0.22),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.sp(18)),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(
                width: 4,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [kAccentBright, kAccent],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                context.sp(20),
                context.sp(14),
                context.sp(16),
                context.sp(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        form.id,
                        style: GoogleFonts.oswald(
                          fontSize: context.sp(11.5),
                          letterSpacing: 1.5,
                          color: kWhite.withOpacity(0.38),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.sp(8),
                          vertical: context.sp(3),
                        ),
                        decoration: BoxDecoration(
                          color: kCardBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: kCardBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_rounded,
                              size: context.sp(12),
                              color: kWhite.withOpacity(0.75),
                            ),
                            SizedBox(width: context.sp(6)),
                            Text(
                              'Patient form',
                              style: GoogleFonts.manrope(
                                fontSize: context.sp(11),
                                color: kWhite.withOpacity(0.8),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: context.sp(10)),
                  Text(
                    form.name,
                    style: GoogleFonts.poppins(
                      fontSize: context.sp(18),
                      fontWeight: FontWeight.w600,
                      color: kWhite,
                    ),
                  ),
                  SizedBox(height: context.sp(4)),
                  Text(
                    'Age ${form.age}',
                    style: GoogleFonts.manrope(
                      fontSize: context.sp(13),
                      color: kWhite.withOpacity(0.6),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  SizedBox(height: context.sp(12)),
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: context.sp(12),
                        color: kWhite.withOpacity(0.35),
                      ),
                      SizedBox(width: context.sp(5)),
                      Text(
                        form.createdDate,
                        style: GoogleFonts.inter(
                          fontSize: context.sp(11.5),
                          color: kWhite.withOpacity(0.45),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(width: context.sp(14)),
                      Icon(
                        Icons.access_time_rounded,
                        size: context.sp(12),
                        color: kWhite.withOpacity(0.35),
                      ),
                      SizedBox(width: context.sp(5)),
                      Text(
                        form.createdTime,
                        style: GoogleFonts.inter(
                          fontSize: context.sp(11.5),
                          color: kWhite.withOpacity(0.45),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Response card: file picker + instructions ───────────────────────────────
class _ResponseCard extends StatelessWidget {
  const _ResponseCard({
    required this.controller,
    required this.selectedFile,
    required this.isSending,
    required this.onPickFile,
    required this.onSend,
  });

  final TextEditingController controller;
  final PlatformFile? selectedFile;
  final bool isSending;
  final VoidCallback onPickFile;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(context.sp(18)),
        border: Border.all(color: kCardBorder, width: 1.1),
      ),
      padding: EdgeInsets.fromLTRB(
        context.sp(18),
        context.sp(16),
        context.sp(18),
        context.sp(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Give response',
            style: GoogleFonts.poppins(
              fontSize: context.sp(16),
              fontWeight: FontWeight.w600,
              color: kWhite,
            ),
          ),
          SizedBox(height: context.sp(6)),
          Text(
            'Upload the prescription and write what the patient should do and avoid.',
            style: GoogleFonts.manrope(
              fontSize: context.sp(12.5),
              color: kWhite.withOpacity(0.6),
            ),
          ),
          SizedBox(height: context.sp(14)),
          TextField(
            controller: controller,
            minLines: 4,
            maxLines: 6,
            style: GoogleFonts.manrope(
              fontSize: context.sp(13),
              color: kWhite,
            ),
            decoration: InputDecoration(
              hintText:
                  'Type your instructions here (what to do / what not to do)...',
              hintStyle: GoogleFonts.manrope(
                fontSize: context.sp(12.5),
                color: kWhite.withOpacity(0.4),
              ),
              filled: true,
              fillColor: const Color(0xFF070624),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(context.sp(14)),
                borderSide: BorderSide(color: kCardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(context.sp(14)),
                borderSide: BorderSide(color: kCardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(context.sp(14)),
                borderSide: BorderSide(color: kAccentBright),
              ),
            ),
          ),
          SizedBox(height: context.sp(14)),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: isSending ? null : onPickFile,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: kAccentBright.withOpacity(0.8)),
                  foregroundColor: kWhite,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.sp(10),
                    vertical: context.sp(8),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                icon: const Icon(Icons.attach_file_rounded),
                label: Text(
                  'Upload prescription',
                  style: GoogleFonts.manrope(
                    fontSize: context.sp(12.5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(width: context.sp(10)),
              Expanded(
                child: Text(
                  selectedFile != null
                      ? selectedFile!.name
                      : 'No file selected',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    fontSize: context.sp(11.5),
                    color: kWhite.withOpacity(0.7),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: context.sp(18)),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isSending ? null : onSend,
              style: ElevatedButton.styleFrom(
                backgroundColor: kAccentBright,
                foregroundColor: kWhite,
                padding: EdgeInsets.symmetric(
                  vertical: context.sp(12),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(context.sp(14)),
                ),
              ),
              icon: isSending
                  ? SizedBox(
                      width: context.sp(14),
                      height: context.sp(14),
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                isSending ? 'Sending...' : 'Give response',
                style: GoogleFonts.manrope(
                  fontSize: context.sp(13.5),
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
import 'package:carousel_slider/carousel_slider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/patient/providers/auth_provider.dart';
import 'package:frontend/start_page.dart';
import 'package:flutter/material.dart';
class PatientHome extends ConsumerStatefulWidget {
  @override
  ConsumerState<PatientHome> createState() => _PatientHomeState();
}

class _PatientHomeState extends ConsumerState<PatientHome> {
  static const Color primaryColor = Color(0xFF1D1F8C);
  static const Color darkColor = Color(0xFF080826);
  final TextEditingController _searchCtrl = TextEditingController();
  int _currentCarouselIndex = 0;

  final List<Map<String, dynamic>> _healthNews = [
    {
      'title': 'New Breakthrough in Heart Disease Treatment',
      'description': 'Researchers discover innovative approach to treating cardiovascular conditions',
      'image': 'health1',
    },
    {
      'title': 'AI-Powered Diagnostic Tools Revolutionize Healthcare',
      'description': 'Machine learning algorithms improve accuracy in medical diagnosis',
      'image': 'health2',
    },
    {
      'title': 'Telemedicine Adoption Reaches New Heights',
      'description': 'Remote consultations become standard practice in modern healthcare',
      'image': 'health3',
    },
  ];

  // Sample doctors list
  final List<Map<String, dynamic>> _doctors = [
    { 'name': 'Dr. Ananya Gupta', 'speciality': 'Cardiologist', 'fee': 0 },
    { 'name': 'Dr. Rajiv Menon', 'speciality': 'General Physician', 'fee': 200 },
    { 'name': 'Dr. Meera Shah', 'speciality': 'Dermatologist', 'fee': 0 },
    { 'name': 'Dr. Vikram Patel', 'speciality': 'Orthopedics', 'fee': 350 },
  ];
  int _doctorTabIndex = 0;

  @override
  Widget build(BuildContext context) {
    const double expandedHeight = 200.0;
    return Scaffold(
      backgroundColor: const Color(0xFF0F0024),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: expandedHeight,
            floating: false,
            pinned: true,
            elevation: 0,
            backgroundColor: primaryColor,
            centerTitle: true,
            leading: Padding(
              padding: const EdgeInsets.only(left: 8.0),
              child: _buildAppBarMenu(),
            ),
            flexibleSpace: LayoutBuilder(
              builder: (context, constraints) {
                final double maxHeight = constraints.maxHeight;
                final bool isCollapsed = maxHeight <= kToolbarHeight + 20;
                final bool isExpanded = maxHeight >= expandedHeight - 10;
                final bg = Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [primaryColor, darkColor],
                    ),
                  ),
                );
                if (isCollapsed) {
                  return Stack(children: [
                    bg,
                    Align(
                      alignment: Alignment.center,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Welcome, Patient',
                          style: GoogleFonts.poppins(
                            textStyle: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]);
                }
                if (isExpanded) {
                  return Stack(children: [
                    bg,
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person, size: 60, color: Colors.white),
                          const SizedBox(height: 16),
                          Text('Welcome Back!', style: GoogleFonts.poppins(textStyle: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold))),
                          const SizedBox(height: 8),
                          Text('Explore your health dashboard', style: GoogleFonts.manrope(textStyle: const TextStyle(color: Colors.white70, fontSize: 16))),
                        ],
                      ),
                    ),
                  ]);
                }
                final double t = ((maxHeight - kToolbarHeight) / (expandedHeight - kToolbarHeight)).clamp(0.0, 1.0);
                return Stack(
                  children: [
                    bg,
                    if (t > 0.25)
                      Opacity(
                        opacity: t,
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.person, size: 60, color: Colors.white),
                              const SizedBox(height: 16),
                              Text('Welcome Back!', style: GoogleFonts.poppins(textStyle: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold))),
                              const SizedBox(height: 8),
                              Text('Explore your health dashboard', style: GoogleFonts.manrope(textStyle: const TextStyle(color: Colors.white70, fontSize: 16))),
                            ],
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.center,
                      child: Opacity(
                        opacity: 1.0 - t,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text('Welcome, Patient', style: GoogleFonts.poppins(textStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18))),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              color: const Color(0xFF0F0024),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Search Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: TextField(
                      controller: _searchCtrl,
                      style: GoogleFonts.manrope(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Search health info, doctors, etc.',
                        hintStyle: GoogleFonts.manrope(color: Colors.white70),
                        filled: true,
                        fillColor: const Color(0xFF1A0F32),
                        prefixIcon: const Icon(Icons.search, color: Colors.white70),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  // Health News Carousel
                  _buildHealthNewsCarousel(),
                  const SizedBox(height: 24),

                  // Doctors section with Free/Paid tabs
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text('Doctors', style: GoogleFonts.poppins(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 12),
                  // Tab switcher for Free / Paid doctors
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        // Simple segmented control instead of TabBar
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF111023),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _doctorTabIndex = 0),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      color: _doctorTabIndex == 0 ? primaryColor : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Center(child: Text('Free', style: TextStyle(color: _doctorTabIndex == 0 ? Colors.white : Colors.white70))),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _doctorTabIndex = 1),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      color: _doctorTabIndex == 1 ? primaryColor : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Center(child: Text('Paid', style: TextStyle(color: _doctorTabIndex == 1 ? Colors.white : Colors.white70))),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Vertical list of doctors (outer CustomScrollView handles scrolling)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            children: (
                              _doctorTabIndex == 0
                                ? _doctors.where((d) => (d['fee'] as int) == 0).toList()
                                : _doctors.where((d) => (d['fee'] as int) > 0).toList()
                            ).map((doc) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildDoctorCard(doc),
                            )).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthNewsCarousel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Health News', style: GoogleFonts.poppins(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              Icon(Icons.article, color: Colors.white70),
            ],
          ),
        ),
        CarouselSlider(
          items: _healthNews.map((news) {
            return Builder(
              builder: (context) {
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A0F32),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(news['title'], style: GoogleFonts.poppins(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text(news['description'], style: GoogleFonts.manrope(color: Colors.white70, fontSize: 14)),
                        // Placeholder for image
                        const SizedBox(height: 12),
                        Container(
                          height: 120,
                          decoration: BoxDecoration(
                            color: Colors.white12,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(child: Icon(Icons.image, color: Colors.white38, size: 48)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          }).toList(),
          options: CarouselOptions(
            height: 220,
            autoPlay: true,
            enlargeCenterPage: true,
            onPageChanged: (index, reason) {
              setState(() {
                _currentCarouselIndex = index;
              });
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_healthNews.length, (index) {
              return Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _currentCarouselIndex == index ? Colors.white : Colors.white24,
                ),
              );
            }),
          ),
        ),
        // Doctor dashboard widgets
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: _buildReportAnalyserCard(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: _buildHistoryCard(),
        ),
      ],
    );
  }

  Widget _buildAppBarMenu() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.menu, color: Colors.white),
      onSelected: (value) async {
        switch (value) {
          case 'contact':
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contact us (TODO)')));
            break;
          case 'logout':
            // call auth provider logout
            try {
              await ref.read(authProvider.notifier).logout();
            } catch (_) {
              // fallback clear
            }
            Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const StartPage()), (route) => false);
            break;
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'contact', child: Text('Contact Us')),
        const PopupMenuItem(value: 'logout', child: Text('Logout')),
      ],
    );
  }

  Widget _buildReportAnalyserCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF6B5CE6), const Color(0xFF4ECDC4)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.analytics, color: Colors.white, size: 32),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Report Analyser', style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 4),
                Text('AI-powered medical report analysis', style: GoogleFonts.manrope(fontSize: 14, color: Colors.white.withOpacity(0.9))),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 20),
        ],
      ),
    );
  }

  Widget _buildHistoryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF111023),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.history, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('View History', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 6),
                Text('See recent activity and patient history', style: GoogleFonts.manrope(color: Colors.white70, fontSize: 14)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 18),
        ],
      ),
    );
  }

  Widget _buildDoctorCard(Map<String, dynamic> doc) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A0F2E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: Colors.white12,
            child: Text(doc['name'][0], style: const TextStyle(color: Colors.white)),
          ),
          const SizedBox(height: 12),
          Text(doc['name'], style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(doc['speciality'], style: GoogleFonts.manrope(color: Colors.white70)),
          const Spacer(),
          Text(doc['fee'] == 0 ? 'Free' : '₹${doc['fee']}', style: GoogleFonts.manrope(color: Colors.white, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
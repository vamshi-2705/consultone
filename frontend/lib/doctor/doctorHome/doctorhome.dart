import "package:flutter/material.dart";
import "package:carousel_slider/carousel_slider.dart";
import 'package:frontend/doctor/docHistory/docHistory.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/doctor/doctorProfile/profile.dart';


class DoctorHome extends StatefulWidget {
  const DoctorHome({super.key});

  @override
  State<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends State<DoctorHome> {
  // Color constants
  static const Color primaryColor = Color(0xFF1D1F8C);
  static const Color darkColor = Color(0xFF080826);
  
  int _selectedTabIndex = 0;
  int _currentCarouselIndex = 0;

  // Sample health news data (will be fetched from API later)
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

  // Sample patient data
  final List<Map<String, dynamic>> _allPatients = [
    {
      'id': 'P-0041',
      'patientName': 'Aria Fernandez',
      'age': 45,
      'diagnosis': 'Acute Myocardial Infarction',
      'type': 'Emergency',
      'status': 'Active',
      'lastVisit': '18 Feb 2026',
    },
    {
      'id': 'P-0040',
      'patientName': 'Marcus Lee',
      'age': 52,
      'diagnosis': 'Type-2 Diabetes Follow-up',
      'type': 'Normal',
      'status': 'Stable',
      'lastVisit': '17 Feb 2026',
    },
    {
      'id': 'P-0039',
      'patientName': 'Sophie Blanc',
      'age': 28,
      'diagnosis': 'Severe Allergic Reaction',
      'type': 'Emergency',
      'status': 'Recovering',
      'lastVisit': '16 Feb 2026',
    },
    {
      'id': 'P-0038',
      'patientName': 'Rayan Okonkwo',
      'age': 38,
      'diagnosis': 'Hypertension Review',
      'type': 'Normal',
      'status': 'Stable',
      'lastVisit': '15 Feb 2026',
    },
    {
      'id': 'P-0037',
      'patientName': 'Emma Thompson',
      'age': 34,
      'diagnosis': 'Pneumonia Treatment',
      'type': 'Emergency',
      'status': 'Recovering',
      'lastVisit': '14 Feb 2026',
    },
    {
      'id': 'P-0036',
      'patientName': 'David Chen',
      'age': 41,
      'diagnosis': 'Routine Check-up',
      'type': 'Normal',
      'status': 'Healthy',
      'lastVisit': '13 Feb 2026',
    },
  ];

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
                      colors: [
                        primaryColor,
                        darkColor,
                      ],
                    ),
                  ),
                );

                if (isCollapsed) {
                  // only show the compact title when fully collapsed
                  return Stack(children: [
                    bg,
                    Align(
                      alignment: Alignment.center,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Welcome, Doctor',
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
                  // only show the expanded content when near full height
                  return Stack(children: [
                    bg,
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.local_hospital,
                            size: 60,
                            color: Colors.white,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Welcome Back!',
                            style: GoogleFonts.poppins(
                              textStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Manage your patients and appointments',
                            style: GoogleFonts.manrope(
                              textStyle: const TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]);
                }

                // intermediate state: cross-fade - Welcome Back not rendered when collapsed
                final double t = ((maxHeight - kToolbarHeight) / (expandedHeight - kToolbarHeight)).clamp(0.0, 1.0);

                return Stack(
                  children: [
                    bg,
                    // Only render Welcome Back when meaningfully expanded (t > 0.25)
                    if (t > 0.25)
                      Opacity(
                        opacity: t,
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.local_hospital,
                                size: 60,
                                color: Colors.white,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Welcome Back!',
                                style: GoogleFonts.poppins(
                                  textStyle: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Manage your patients and appointments',
                                style: GoogleFonts.manrope(
                                  textStyle: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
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
                          child: Text(
                            'Welcome, Doctor',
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
                    ),
                  ],
                );
              },
            ),
          ),
          // Content section
          SliverToBoxAdapter(
            child: Container(
              color: const Color(0xFF0F0024),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Health News Carousel
                  _buildHealthNewsCarousel(),
                  const SizedBox(height: 24),
                  // Report Analyser Feature Card
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildReportAnalyserCard(),
                  ),
                  const SizedBox(height: 16),
                  // View History Card
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildHistoryCard(),
                  ),
                  const SizedBox(height: 24),
                  // Tab View for Cases
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildTabView(),
                  ),
                  const SizedBox(height: 100), // Space for floating button
                ],
              ),
            ),
          ),
        ],
      ),
      // Floating Chatbot Icon
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          // TODO: Open chatbot popup
          _showChatbotDialog(context);
        },
        backgroundColor: primaryColor,
        child: const Icon(Icons.chat_bubble, color: Colors.white),
      ),
    );
  }

  Widget _buildHealthNewsCarousel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Health News',
                style: GoogleFonts.poppins(
                  textStyle: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Row(
                children: List.generate(
                  _healthNews.length,
                  (index) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _currentCarouselIndex == index
                            ? primaryColor
                            : Colors.grey.withOpacity(0.3),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        CarouselSlider.builder(
          itemCount: _healthNews.length,
          itemBuilder: (context, index, realIndex) {
            final news = _healthNews[index];
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primaryColor.withOpacity(0.8),
                    darkColor.withOpacity(0.8),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.article,
                    color: Colors.white,
                    size: 30,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    news['title'],
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    news['description'],
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.8),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          },
          options: CarouselOptions(
            height: (MediaQuery.of(context).size.height * 0.22).clamp(140.0, 260.0),
            viewportFraction: 0.9,
            autoPlay: true,
            autoPlayInterval: const Duration(seconds: 4),
            autoPlayAnimationDuration: const Duration(milliseconds: 800),
            autoPlayCurve: Curves.fastOutSlowIn,
            enlargeCenterPage: true,
            onPageChanged: (index, reason) {
              setState(() {
                _currentCarouselIndex = index;
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildReportAnalyserCard() {
    return GestureDetector(
      onTap: () {
        // TODO: Navigate to Report Analyser
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF6B5CE6),
              const Color(0xFF4ECDC4),
            ],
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
              child: const Icon(
                Icons.analytics,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Report Analyser',
                    style: GoogleFonts.poppins(
                      textStyle: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'AI-powered medical report analysis',
                    style: GoogleFonts.manrope(
                      textStyle: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryCard() {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => Dochistory()));
      },
      child: Container(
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
                  Text(
                    'View History',
                    style: GoogleFonts.poppins(
                      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'See recent activity and patient history',
                    style: GoogleFonts.manrope(textStyle: TextStyle(color: Colors.white70, fontSize: 14)),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildTabView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Patients',
          style: GoogleFonts.poppins(
            textStyle: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Tab Bar
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1D3F),
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            children: [
              _buildTabButton('All Cases', Icons.grid_view, 0),
              _buildTabButton('Emergency', Icons.add_circle_outline, 1),
              _buildTabButton('Normal', Icons.favorite_outline, 2),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // Tab Content
        _buildTabContent(),
      ],
    );
  }

  Widget _buildTabButton(String label, IconData icon, int index) {
    final isSelected = _selectedTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedTabIndex = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF2D3E91) : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected ? Colors.white : const Color(0xFFA0A2B3),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFFA0A2B3),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBarMenu() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.dashboard, color: Colors.white),
      onSelected: (value) {
        switch (value) {
          case 'profile':
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DoctorProfileScreen()));
            break;
          case 'contact':
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contact us (TODO)')));
            break;
          case 'dashboard':
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Go to dashboard (TODO)')));
            break;
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'profile', child: Text('Profile')),
        const PopupMenuItem(value: 'contact', child: Text('Contact Us')),
      ],
    );
  }

  Widget _buildTabContent() {
    List<Map<String, dynamic>> filteredPatients = [];
    
    if (_selectedTabIndex == 0) {
      // All Cases
      filteredPatients = _allPatients;
    } else if (_selectedTabIndex == 1) {
      // Emergency
      filteredPatients = _allPatients.where((p) => p['type'] == 'Emergency').toList();
    } else {
      // Normal
      filteredPatients = _allPatients.where((p) => p['type'] == 'Normal').toList();
    }

    if (filteredPatients.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Text(
            'No patients found',
            style: TextStyle(
              color: Colors.grey[400],
              fontSize: 16,
            ),
          ),
        ),
      );
    }

    return Column(
      children: filteredPatients.map((patient) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _buildPatientCard(patient),
      )).toList(),
    );
  }

  Widget _buildPatientCard(Map<String, dynamic> patient) {
    final isEmergency = patient['type'] == 'Emergency';
    final accentColor = isEmergency ? const Color(0xFFFF6B9D) : const Color(0xFF4ECDC4);
    final avatarRadius = (MediaQuery.of(context).size.width * 0.07).clamp(16.0, 36.0);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A0F2E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        children: [
          // Left accent bar
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
              ),
            ),
          ),
          // Card content with responsiveness
          Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 420;
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: avatarRadius,
                            backgroundColor: accentColor.withOpacity(0.2),
                            child: Text(
                              patient['patientName'][0],
                              style: TextStyle(
                                color: accentColor,
                                fontSize: (avatarRadius * 0.7),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  patient['patientName'],
                                  style: GoogleFonts.poppins(
                                    textStyle: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${patient['age']} years • ${patient['diagnosis']}',
                                  style: GoogleFonts.manrope(
                                    textStyle: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey[400],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: accentColor.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  patient['type'],
                                  style: GoogleFonts.oswald(
                                    textStyle: TextStyle(
                                      fontSize: 11,
                                      color: accentColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Last visit: ${patient['lastVisit']}',
                                style: GoogleFonts.manrope(
                                  textStyle: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[500],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey.withOpacity(0.2),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.chevron_right,
                                  color: Colors.grey[400],
                                  size: 20,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _getStatusColor(patient['status']),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  );
                }

                // Wide layout
                return Row(
                  children: [
                    CircleAvatar(
                      radius: avatarRadius,
                      backgroundColor: accentColor.withOpacity(0.2),
                      child: Text(
                        patient['patientName'][0],
                        style: TextStyle(
                          color: accentColor,
                          fontSize: (avatarRadius * 0.7),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            patient['patientName'],
                            style: GoogleFonts.poppins(
                              textStyle: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${patient['age']} years • ${patient['diagnosis']}',
                            style: GoogleFonts.manrope(
                              textStyle: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[400],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: accentColor.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  patient['type'],
                                  style: GoogleFonts.oswald(
                                    textStyle: TextStyle(
                                      fontSize: 11,
                                      color: accentColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Last visit: ${patient['lastVisit']}',
                                style: GoogleFonts.manrope(
                                  textStyle: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[500],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.grey.withOpacity(0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.chevron_right,
                            color: Colors.grey[400],
                            size: 20,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _getStatusColor(patient['status']),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Active':
      case 'Recovering':
        return Colors.orange;
      case 'Stable':
      case 'Healthy':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  void _showChatbotDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1A0F2E),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                color: primaryColor,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                'AI Medical Assistant',
                style: GoogleFonts.poppins(
                  textStyle: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Get instant answers to medical questions',
                style: GoogleFonts.manrope(
                  textStyle: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[400],
                  ),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    // TODO: Open full chatbot interface
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Start Chat',
                    style: GoogleFonts.manrope(
                      textStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Close',
                  style: GoogleFonts.manrope(textStyle: const TextStyle(color: Colors.grey)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

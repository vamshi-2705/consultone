import "package:flutter/material.dart";
import "package:carousel_slider/carousel_slider.dart";
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/doctor/docHistory/docHistory.dart';
import 'package:frontend/health_news/health_news_provider.dart';
import 'package:frontend/reportAnalyzer/report_analyzer_page.dart';
import 'package:frontend/consultAi/consultAi_page.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/doctor/doctorProfile/profile.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';


class DoctorHome extends ConsumerStatefulWidget {
  const DoctorHome({super.key});

  @override
  ConsumerState<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends ConsumerState<DoctorHome> {
  // Color constants
  static const Color primaryColor = Color(0xFF1D1F8C);
  static const Color darkColor = Color(0xFF080826);
  
  int _selectedTabIndex = 0;
  int _currentCarouselIndex = 0;


  @override
  void initState() {
    super.initState();
  }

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
                final double topPad = MediaQuery.of(context).padding.top;
                final double collapsedHeight = kToolbarHeight + topPad;
                final bool isCollapsed = maxHeight <= collapsedHeight + 1;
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
                  // Collapsed: show only the compact title (no logo/subtitle)
                  return Stack(children: [
                    bg,
                    Align(
                      alignment: Alignment.center,
                      child: Text(
                        'Welcome Back!',
                        style: GoogleFonts.poppins(
                          textStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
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
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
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
                    ),
                  ]);
                }

                // intermediate state: cross-fade the expanded header out, and the compact
                // title in. Logo/subtitle fade away as the bar shrinks.
                final double t = ((maxHeight - collapsedHeight) /
                    (expandedHeight - collapsedHeight))
                  .clamp(0.0, 1.0);

                return Stack(
                  children: [
                    bg,
                    Opacity(
                      opacity: t,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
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
                      ),
                    ),
                    Align(
                      alignment: Alignment.center,
                      child: Opacity(
                        opacity: 1.0 - t,
                        child: Text(
                          'Welcome Back!',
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
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ConsultaiPage()),
          );
        },
        backgroundColor: primaryColor,
        child: const Icon(Icons.chat_bubble, color: Colors.white),
      ),
    );
  }

Widget _buildHealthNewsCarousel() {
  final newsAsync = ref.watch(newsProvider);

  return newsAsync.when(
    loading: () => const Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: CircularProgressIndicator(color: primaryColor),
      ),
    ),
    error: (error, stack) => const Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Text(
          "Failed to load news",
          style: TextStyle(color: Colors.white),
        ),
      ),
    ),
    data: (healthNews) {
      if (healthNews.isEmpty) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              "No health news available",
              style: TextStyle(color: Colors.white),
            ),
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text(
              'Health News',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),

          CarouselSlider.builder(
            itemCount: healthNews.length,
            itemBuilder: (context, index, realIndex) {
              final news = healthNews[index];
              final imageUrl = news['image'];
              final title = news['title'];
              final url = news['url'];

              return GestureDetector(
                onTap: () async {
                  if (url != null && url.toString().startsWith('http')) {
                    await launchUrl(Uri.parse(url),
                        mode: LaunchMode.externalApplication);
                  }
                },
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: primaryColor,
                            child: const Icon(Icons.image,
                                color: Colors.white),
                          ),
                        ),
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                Colors.black87,
                                Colors.transparent
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 16,
                          left: 16,
                          right: 16,
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      ],
                    ),
                  ),
                ),
              );
            },
            options: CarouselOptions(
              height: 200,
              autoPlay: true,
              enlargeCenterPage: true,
              viewportFraction: 0.9,
              onPageChanged: (index, reason) {
                setState(() {
                  _currentCarouselIndex = index;
                });
              },
            ),
          ),
        ],
      );
    },
  );
}

  Widget _buildReportAnalyserCard() {
    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_)=>ReportAnalyzerPage()));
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
        // Tab Bar (styled to match History tab bar pill)
        Container(
          height: 48,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFF0A093A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withOpacity(0.3),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              _buildTabButton('All Cases', Icons.grid_view_rounded, 0),
              _buildTabButton('Emergency', Icons.add_circle_outline_rounded, 1),
              _buildTabButton('Normal', Icons.favorite_border_rounded, 2),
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: isSelected
              ? BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1D1F8C), Color(0xFF3D40CC)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF3D40CC).withOpacity(0.5),
                      blurRadius: 14,
                      spreadRadius: 1,
                    ),
                  ],
                )
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : Colors.white.withOpacity(0.6),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.manrope(
                    textStyle: TextStyle(
                      color:
                          isSelected ? Colors.white : Colors.white.withOpacity(0.6),
                      fontSize: 11.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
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
    final sw = MediaQuery.of(context).size.width;
    double sp(double base) => base * (sw / 390).clamp(0.82, 1.22);

    final isEmergency = patient['type'] == 'Emergency';
    final typeColor = isEmergency
        ? const Color(0xFFFF4C6A) // matches doc history emergency
        : const Color(0xFF00D4AA); // matches doc history normal
    final typeIcon =
        isEmergency ? Icons.local_hospital_rounded : Icons.healing_rounded;
    final typeLabel = isEmergency ? 'Emergency' : 'Normal';

    Widget typeBadge() {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: sp(9), vertical: sp(3.5)),
        decoration: BoxDecoration(
          color: typeColor.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: typeColor.withOpacity(0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(typeIcon, size: sp(10.5), color: typeColor),
            SizedBox(width: sp(4)),
            Text(
              typeLabel,
              style: GoogleFonts.oswald(
                fontSize: sp(10.5),
                letterSpacing: 0.8,
                color: typeColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: EdgeInsets.only(bottom: sp(13)),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0B38), // matches doc history card face
        borderRadius: BorderRadius.circular(sp(18)),
        border: Border.all(color: const Color(0x331D1F8C), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.22),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(sp(18)),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(
                width: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [typeColor, typeColor.withOpacity(0.2)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(sp(20), sp(14), sp(14), sp(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        (patient['id'] ?? '').toString(),
                        style: GoogleFonts.oswald(
                          fontSize: sp(11.5),
                          letterSpacing: 1.5,
                          color: Colors.white.withOpacity(0.38),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      typeBadge(),
                    ],
                  ),
                  SizedBox(height: sp(7)),
                  Text(
                    (patient['patientName'] ?? '').toString(),
                    style: GoogleFonts.poppins(
                      fontSize: sp(16.5),
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: sp(3)),
                  Text(
                    (patient['diagnosis'] ?? '').toString(),
                    style: GoogleFonts.manrope(
                      fontSize: sp(12.5),
                      color: Colors.white.withOpacity(0.58),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  SizedBox(height: sp(13)),
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: sp(12),
                        color: Colors.white.withOpacity(0.35),
                      ),
                      SizedBox(width: sp(5)),
                      Text(
                        (patient['lastVisit'] ?? '').toString(),
                        style: GoogleFonts.inter(
                          fontSize: sp(11.5),
                          color: Colors.white.withOpacity(0.45),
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


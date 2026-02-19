import 'package:flutter/material.dart';
import 'package:frontend/doctor/doctorResponse/docChat.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/doctor/doctorhome.dart';
import 'package:frontend/patient/screens/patient_signup.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  runApp(const ProviderScope(child: MainApp()));
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});
  
  @override
  Widget build(BuildContext context) {
    final base = ThemeData.dark();
    final textTheme = base.textTheme;

    final appTextTheme = TextTheme(
      headlineLarge: GoogleFonts.poppins(textStyle: textTheme.headlineLarge),
      headlineMedium: GoogleFonts.poppins(textStyle: textTheme.headlineMedium),
      headlineSmall: GoogleFonts.poppins(textStyle: textTheme.headlineSmall),
      titleLarge: GoogleFonts.manrope(textStyle: textTheme.titleLarge),
      titleMedium: GoogleFonts.manrope(textStyle: textTheme.titleMedium),
      titleSmall: GoogleFonts.manrope(textStyle: textTheme.titleSmall),
      bodyLarge: GoogleFonts.manrope(textStyle: textTheme.bodyLarge),
      bodyMedium: GoogleFonts.manrope(textStyle: textTheme.bodyMedium),
      bodySmall: GoogleFonts.manrope(textStyle: textTheme.bodySmall),
      labelLarge: GoogleFonts.oswald(textStyle: textTheme.labelLarge),
      labelSmall: GoogleFonts.oswald(textStyle: textTheme.labelSmall),
    );

    final theme = base.copyWith(
      textTheme: appTextTheme,
      scaffoldBackgroundColor: const Color(0xFF0F0024),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: const Color(0xFF1D1F8C),
        centerTitle: true,
        foregroundColor: Colors.white,
        titleTextStyle: GoogleFonts.poppins(
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white),
        ),
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: const DoctorHome(),
    );
  }
}
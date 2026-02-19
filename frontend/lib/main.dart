import 'package:flutter/material.dart';
import 'package:frontend/doctor/docChat.dart';
import 'package:frontend/doctor/docHistory.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Docchat()
    );
  }
}

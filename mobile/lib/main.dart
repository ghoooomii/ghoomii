import 'package:flutter/material.dart';

void main() {
  runApp(const GhoomiApp());
}

class GhoomiApp extends StatelessWidget {
  const GhoomiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(title: "Ghoomi", home: const HomeScreen());
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Ghoomi")),
      body: const Center(child: Text("Travel Planner MVP")),
    );
  }
}

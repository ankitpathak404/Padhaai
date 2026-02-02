import 'package:flutter/material.dart';
import 'dart:async';
import 'package:sihapp/auth/LoginRolePage.dart';
import 'package:sihapp/services/session_service.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  String getThemedImage(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return isDarkMode ? 'assets/light/logo.png' : 'assets/dark/logo.png';
  }

  final SessionService _sessionService = SessionService();

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    await Future.delayed(const Duration(seconds: 3));
    
    final bool loggedIn = await _sessionService.isLoggedIn();
    if (loggedIn) {
      final type = await _sessionService.getUserType();
      if (mounted) {
        if (type == 'student') {
          Navigator.pushReplacementNamed(context, '/student_home');
        } else if (type == 'faculty') {
          Navigator.pushReplacementNamed(context, '/faculty_home');
        } else {
          _goToLogin();
        }
      }
    } else {
      _goToLogin();
    }
  }

  void _goToLogin() {
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/login_role');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              getThemedImage(context),
              scale: 3,
            ),
            const SizedBox(height: 10),
            Text(
              "SIH",
              style: TextStyle(
                color: Theme.of(context).colorScheme.inversePrimary,
                fontWeight: FontWeight.bold,
                fontSize: 30,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

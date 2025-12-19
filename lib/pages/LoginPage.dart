import 'package:sihapp/components/my_buttons.dart';
import 'package:sihapp/pages/FacultyLoginPage.dart';
import 'package:sihapp/pages/StudentLoginPage.dart';
import 'package:flutter/material.dart';

class LoginPage extends StatefulWidget {
  final void Function()? onTap;

  LoginPage({super.key, required this.onTap});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  // 0: Selection, 1: Student, 2: Faculty
  int _currentView = 0;

  String getThemedImage(bool isDarkMode) {
    return isDarkMode ? 'assets/dark/logo.png' : 'assets/light/logo.png';
  }

  void selectStudent() {
    setState(() {
      _currentView = 1;
    });
  }

  void selectFaculty() {
    setState(() {
      _currentView = 2;
    });
  }

  void backToSelection() {
    setState(() {
      _currentView = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    bool isDarkMode = MediaQuery.of(context).platformBrightness == Brightness.dark;

    if (_currentView == 1) {
      return StudentLoginPage(onTap: widget.onTap, onBack: backToSelection);
    } else if (_currentView == 2) {
      return FacultyLoginPage(onTap: widget.onTap, onBack: backToSelection);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Logo
              Image.asset(
                getThemedImage(isDarkMode),
                width: 150,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 50),

              Text(
                "Select Role",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              
              const SizedBox(height: 30),

              // Student Button
              MyButtons(
                text: "Student Login",
                onTap: selectStudent,
              ),

              const SizedBox(height: 20),

              // Faculty Button
              MyButtons(
                text: "Faculty Login",
                onTap: selectFaculty,
              ),

              const SizedBox(height: 20),
              
              // Register Link
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text("Don't have an account?"),
                  GestureDetector(
                    onTap: widget.onTap,
                    child: Text(
                      " Register here",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

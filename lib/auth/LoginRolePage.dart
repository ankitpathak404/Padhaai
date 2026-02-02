import 'package:flutter/material.dart';
import 'package:sihapp/components/my_buttons.dart';
import '/pages/StudentLoginPage.dart';
import '/pages/FacultyLoginPage.dart';
import '/pages/StudentRegisterPage.dart';

import '/pages/FacultyRegisterPage.dart';

class LoginRolePage extends StatelessWidget {
  const LoginRolePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                Theme.of(context).brightness == Brightness.dark
                    ? 'assets/light/logo.png'
                    : 'assets/dark/logo.png',
                width: 150,
              ),

              const SizedBox(height: 40),

              Text(
                "Login As",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.inversePrimary,
                ),
              ),

              const SizedBox(height: 30),

              // ---------------- Student Login ----------------
              MyButtons(
                text: "Student",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StudentLoginPage(
                        // Register button inside login page
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StudentRegisterPage(
                                onBack: () => Navigator.pop(context),
                              ),
                            ),
                          );
                        },
                        // Back button on login page
                        onBack: () => Navigator.pop(context),
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              // ---------------- Faculty Login ----------------
              MyButtons(
                text: "Faculty",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FacultyLoginPage(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FacultyRegisterPage(
                                onBack: () => Navigator.pop(context),
                              ),
                            ),
                          );
                        },
                        onBack: () => Navigator.pop(context),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

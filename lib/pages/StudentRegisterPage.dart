import 'package:flutter/material.dart';
import 'package:sihapp/components/my_buttons.dart';
import 'package:sihapp/components/my_textfield.dart';
import 'package:sihapp/services/mysql_service.dart';
import 'package:sihapp/services/session_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StudentRegisterPage extends StatefulWidget {
  final VoidCallback onBack;

  const StudentRegisterPage({super.key, required this.onBack});

  @override
  State<StudentRegisterPage> createState() => _StudentRegisterPageState();
}

class _StudentRegisterPageState extends State<StudentRegisterPage> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController cgpaController = TextEditingController();
  final TextEditingController semesterController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final MySQLService _mysqlService = MySQLService();
  final SessionService _sessionService = SessionService();

  String getThemedImage(bool isDarkMode) {
    return isDarkMode ? 'assets/dark/logo.png' : 'assets/light/logo.png';
  }

  Future<void> registerStudent() async {
    final String name = nameController.text.trim();
    final String email = emailController.text.trim();
    final String phone = phoneController.text.trim();
    final String password = passwordController.text;

    if (name.isEmpty || email.isEmpty || phone.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill all required fields")),
      );
      return;
    }

    // Email validation
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid email address")),
      );
      return;
    }

    // Phone validation
    final phoneRegex = RegExp(r'^\+?[0-9]{10,15}$');
    if (!phoneRegex.hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid phone number (10-15 digits)")),
      );
      return;
    }

    // Password validation
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Password must be at least 6 characters long")),
      );
      return;
    }

    final double? cgpa =
        cgpaController.text.isEmpty ? null : double.tryParse(cgpaController.text);
    if (cgpaController.text.isNotEmpty && cgpa == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid CGPA")),
      );
      return;
    }

    final int? semester = semesterController.text.isEmpty
        ? null
        : int.tryParse(semesterController.text);
    if (semesterController.text.isNotEmpty && (semester == null || semester < 1 || semester > 8)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid semester (1-8)")),
      );
      return;
    }

    try {
      final response = await _mysqlService.registerStudent(
        name: name,
        email: email,
        password: password,
        phone: phone,
        cgpa: cgpa?.toString(),
        semester: semester,
      );

      if (response["status"] == "student_registered") {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Registration successful")),
          );
          Navigator.pop(context);
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(response["error"] ?? "Registration failed")),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e")),
        );
      }
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    cgpaController.dispose();
    semesterController.dispose();
    phoneController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isDarkMode =
        MediaQuery.of(context).platformBrightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onBack,
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25.0),
          child: SingleChildScrollView(
            child: Column(
              children: [
                Image.asset(getThemedImage(isDarkMode), width: 150),
                const SizedBox(height: 25),

                const Text(
                  "Student Registration",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 25),

                MyTextField(
                  hintText: "Full Name",
                  obscureText: false,
                  controller: nameController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "CGPA (optional)",
                  obscureText: false,
                  controller: cgpaController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Semester (optional)",
                  obscureText: false,
                  controller: semesterController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Phone Number",
                  obscureText: false,
                  controller: phoneController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Email",
                  obscureText: false,
                  controller: emailController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Password",
                  obscureText: true,
                  controller: passwordController,
                ),

                const SizedBox(height: 30),

                MyButtons(
                  text: "Register",
                  onTap: registerStudent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

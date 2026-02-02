import 'package:flutter/material.dart';
import 'package:sihapp/components/my_buttons.dart';
import 'package:sihapp/components/my_textfield.dart';
import 'package:sihapp/services/mysql_service.dart';

class FacultyRegisterPage extends StatefulWidget {
  final VoidCallback onBack;

  const FacultyRegisterPage({super.key, required this.onBack});

  @override
  State<FacultyRegisterPage> createState() => _FacultyRegisterPageState();
}

class _FacultyRegisterPageState extends State<FacultyRegisterPage> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController qualificationController = TextEditingController();
  final TextEditingController experienceController = TextEditingController();
  final TextEditingController specializationController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  final MySQLService _mysqlService = MySQLService();

  String getThemedImage(bool isDarkMode) {
    return isDarkMode ? 'assets/dark/logo.png' : 'assets/light/logo.png';
  }

  Future<void> registerFaculty() async {
    final String name = nameController.text.trim();
    final String email = emailController.text.trim();
    final String phone = phoneController.text.trim();
    final String qualification = qualificationController.text.trim();
    final String experienceStr = experienceController.text.trim();
    final String specialization = specializationController.text.trim();
    final String password = passwordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill all required fields (Name, Email, Password)")),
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

    // Phone validation (Optional, but if filled should be numeric and reasonable length)
    if (phone.isNotEmpty) {
      final phoneRegex = RegExp(r'^\+?[0-9]{10,15}$');
      if (!phoneRegex.hasMatch(phone)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please enter a valid phone number (10-15 digits)")),
        );
        return;
      }
    }

    // Password validation (Minimum length)
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Password must be at least 6 characters long")),
      );
      return;
    }

    // Experience validation
    int? experienceYears;
    if (experienceStr.isNotEmpty) {
      experienceYears = int.tryParse(experienceStr);
      if (experienceYears == null || experienceYears < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please enter a valid number of years for experience")),
        );
        return;
      }
    }

    try {
      final response = await _mysqlService.registerFaculty(
        name: name,
        email: email,
        password: password,
        phone: phone.isNotEmpty ? phone : null,
        qualification: qualification.isNotEmpty ? qualification : null,
        experienceYears: experienceYears,
        specialization: specialization.isNotEmpty ? specialization : null,
      );

      if (response["status"] == "faculty_registered" || response["status"] == "success") {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Faculty registration successful")),
        );
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(response["error"] ?? "Registration failed")),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: ${e.toString()}")),
      );
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    qualificationController.dispose();
    experienceController.dispose();
    specializationController.dispose();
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
                  "Faculty Registration",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 25),

                MyTextField(
                  hintText: "Full Name *",
                  obscureText: false,
                  controller: nameController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Email *",
                  obscureText: false,
                  controller: emailController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Phone Number",
                  obscureText: false,
                  controller: phoneController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Qualification",
                  obscureText: false,
                  controller: qualificationController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Experience (Years)",
                  obscureText: false,
                  controller: experienceController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Specialization",
                  obscureText: false,
                  controller: specializationController,
                ),

                const SizedBox(height: 20),

                MyTextField(
                  hintText: "Password *",
                  obscureText: true,
                  controller: passwordController,
                ),

                const SizedBox(height: 30),

                MyButtons(
                  text: "Register",
                  onTap: registerFaculty,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

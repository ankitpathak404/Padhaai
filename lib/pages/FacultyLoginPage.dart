import 'package:flutter/material.dart';
import 'package:sihapp/components/my_buttons.dart';
import 'package:sihapp/components/my_textfield.dart';
import '../services/mysql_service.dart';
import '../services/session_service.dart';

class FacultyLoginPage extends StatefulWidget {
  final void Function()? onTap;
  final VoidCallback onBack; // Callback to go back to role selection

  FacultyLoginPage({super.key, required this.onTap, required this.onBack});

  @override
  State<FacultyLoginPage> createState() => _FacultyLoginPageState();
}

class _FacultyLoginPageState extends State<FacultyLoginPage> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  String getThemedImage(bool isDarkMode) {
    return isDarkMode ? 'assets/dark/logo.png' : 'assets/light/logo.png';
  }


  final MySQLService _mysqlService = MySQLService();
  final SessionService _sessionService = SessionService();
  bool _isLoading = false;

  void login() async {
    if (emailController.text.isEmpty || passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill all fields")),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await _mysqlService.login(
        emailController.text,
        passwordController.text,
        'faculty',
      );

      if (response.containsKey('error')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(response['error'])),
          );
        }
      } else {
        // Success
        await _sessionService.saveSession(
          userId: (response['id'] ?? '').toString(),
          userName: (response['name'] ?? 'Faculty').toString(),
          userType: 'faculty',
        );

        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(context, '/faculty_home', (route) => false);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Login error: $e")),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }


  @override
  Widget build(BuildContext context) {
    bool isDarkMode = MediaQuery.of(context).platformBrightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
       appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: widget.onBack,
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25.0),
          child: SingleChildScrollView(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo
                  Image.asset(
                    getThemedImage(isDarkMode),
                    width: 150,   // set desired width// set desired height
                    fit: BoxFit.contain, // optional, controls how the image fits
                  ),
                  const SizedBox(height: 25),

                  Text(
                    "Faculty Login",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 25),

                  // Email Field
                  MyTextField(
                    hintText: "Email",
                    obscureText: false,
                    controller: emailController,
                  ),

                  const SizedBox(height: 25),

                  // Password Field
                  MyTextField(
                    hintText: "Password",
                    obscureText: true,
                    controller: passwordController,
                  ),

                  const SizedBox(height: 10),

                  // Forgot Password
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap:()=> Navigator.pushNamed(context,'/forgotpassword'),
                        child: Text(
                          "Forgot password?",
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 25),

                   // Sign-in Button
                  _isLoading 
                    ? const CircularProgressIndicator()
                    : MyButtons(
                        text: "Login",
                        onTap: login,
                      ),



                  const SizedBox(height: 10),

                  // Don't Have an Account? Register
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

                ]
            ),
          ),
        ),
      ),
    );
  }
}

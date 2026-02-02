import 'package:flutter/material.dart';
import 'package:sihapp/Nearby/Nearbyhandler.dart';
import 'package:sihapp/pages/DownloadPage.dart';
import 'package:sihapp/pages/JoinClassRoomPage.dart';
import 'package:sihapp/pages/NearbyReceive.dart';
import 'package:sihapp/pages/NearbySend.dart';
import 'package:sihapp/pages/NearbyViewPage.dart';
import 'package:sihapp/pages/NewClassroomPage.dart';
import 'package:sihapp/pages/ForgetPasswordPage.dart';
import 'package:sihapp/pages/CreateLecturePage.dart';
import 'package:sihapp/pages/FacultyHomePage.dart';
import 'package:sihapp/pages/HomePage.dart';
import 'package:sihapp/pages/ProfilePage.dart';
import 'package:sihapp/pages/StudentHomePage.dart';
import 'package:sihapp/pages/UploadPage.dart';
import 'package:sihapp/pages/BoardPlusPage.dart';
import 'package:sihapp/pages/SplashPage.dart';
import 'package:sihapp/auth/LoginRolePage.dart';
import 'package:sihapp/pages/StudentLoginPage.dart';
import 'package:sihapp/pages/FacultyLoginPage.dart';
import 'Theme/darkmode.dart';
import 'Theme/lightmode.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://npzbjdooqirylftvjpuo.supabase.co',
    anonKey: 'sb_publishable_c6Mv_6NGYA7RHSCefBGASA_hV2c3kEb',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Padhaai',
      theme:lightMode,
      darkTheme: darkMode,
      home:  SplashPage(),
      debugShowCheckedModeBanner: false,
      routes: {
        '/home': (context) =>  HomePage(),
        '/student_home': (context) => StudentHomePage(),
        '/faculty_home': (context) => FacultyHomePage(),
        '/newclassroom':(context)=>CreateLecturePage(),
        '/profile': (context) =>  ProfilePage(),
        '/forgotpassword': (context) =>  ForgotPage(),
        '/downloading':(context)=> DownloadPage(),
        '/nearbypage':(context)=>NearbyviewPage(),
        '/nearbysend':(context)=>NearbysendPage(),
        '/nearbyreceive':(context)=>NearbyreceivePage(),
        '/upload': (context) => const UploadPage(),
        '/login_role': (context) => const LoginRolePage(),
        '/student_login': (context) => StudentLoginPage(
          onTap: () => Navigator.pushNamed(context, '/student_register'),
          onBack: () => Navigator.pop(context),
        ),
        '/faculty_login': (context) => FacultyLoginPage(
          onTap: () => Navigator.pushNamed(context, '/faculty_register'),
          onBack: () => Navigator.pop(context),
        ),
        '/board_plus': (context) => const BoardPlusPage(),

      },
    );
  }
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'package:sihapp/components/homeCard.dart';
import 'package:sihapp/pages/CoursesPage.dart';
import 'package:sihapp/pages/FacultyCoursesPage.dart';
import 'package:sihapp/pages/AttendanceReportPage.dart';
import 'package:sihapp/pages/CreateLecturePage.dart';
import 'package:sihapp/pages/BoardPlusPage.dart';

import 'package:sihapp/services/mysql_service.dart';
import 'package:sihapp/services/session_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FacultyHomePage extends StatefulWidget {
  const FacultyHomePage({super.key});

  @override
  State<FacultyHomePage> createState() => _FacultyHomePageState();
}

class _FacultyHomePageState extends State<FacultyHomePage> {
  final MySQLService _mysqlService = MySQLService();
  final SessionService _sessionService = SessionService();
  String? _facultyId;
  String? _userName;
  List<Map<String, dynamic>> _lectures = [];
  bool _isLoading = true;
  late RealtimeChannel _updateChannel;

  @override
  void initState() {
    super.initState();
    _loadSession();
    _setupRealtimeListener();
  }

  Future<void> _loadSession() async {
    final session = await _sessionService.getSession();
    setState(() {
      _facultyId = session['userId'];
      _userName = session['userName'];
    });
    if (_facultyId != null) {
      _loadLectures();
    }
  }

  void _setupRealtimeListener() {
    _updateChannel = Supabase.instance.client.channel('global_updates');
    _updateChannel.onBroadcast(
      event: 'refresh_lectures',
      callback: (payload) {
        debugPrint("Faculty: Received real-time refresh signal");
        _loadLectures();
      },
    ).subscribe();
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_updateChannel);
    super.dispose();
  }

  Future<void> _loadLectures() async {
    if (_facultyId == null) return;
    try {
      final lectures = await _mysqlService.fetchFacultyLectures(_facultyId!);
      setState(() {
        _lectures = lectures;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error loading lectures: $e")),
      );
    }
  }

  void onTapNewRoom() => Navigator.pushNamed(context, '/newclassroom').then((_) => _loadLectures());
  void onTapRecorded() => Navigator.pushNamed(context, '/upload');
  void onTapBoardPlus() => Navigator.pushNamed(context, '/board_plus');

  void onTapCourses() {
    if (_facultyId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FacultyCoursesPage(facultyId: _facultyId!),
      ),
    ).then((_) => _loadLectures());
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primary,
      appBar: AppBar(
        title: Text(
          "PADAAI",
          style: GoogleFonts.roboto(
            color: Theme.of(context).colorScheme.inversePrimary,
            fontWeight: FontWeight.w900,
            fontSize: 25,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: _loadLectures,
        child: Stack(
          children: [
            // Lottie animation background
            SizedBox(
              width: screenWidth,
              height: 300,
              child: Lottie.asset(
                'assets/STUDENT.json',
                fit: BoxFit.cover,
              ),
            ),

            // Scrollable content
            SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  const SizedBox(height: 300),
                  Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      minHeight: MediaQuery.of(context).size.height - 300,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(24),
                        topRight: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      children: [
                        const SizedBox(height: 16),
                        HomeCard(
                          recordedLabel: 'Upload',
                          onTapRecorded: onTapRecorded,
                          onTapNewRoom: onTapNewRoom,
                          onTapCourses: onTapCourses,
                          onTapBoardPlus: onTapBoardPlus,
                        ),
                        const SizedBox(height: 16),

                        // Section title
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              "Your Classes",
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.inversePrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // List of classes
                        _isLoading
                            ? const Padding(
                                padding: EdgeInsets.all(20.0),
                                child: CircularProgressIndicator(),
                              )
                            : _lectures.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(20.0),
                                    child: Text(
                                      "No classes found",
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.inversePrimary.withOpacity(0.5),
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    physics: const NeverScrollableScrollPhysics(),
                                    shrinkWrap: true,
                                    itemCount: _lectures.length,
                                    itemBuilder: (context, index) {
                                      final classData = _lectures[index];
                                      
                                      // Map numeric mode to String labels
                                      String classStatus = "Recorded";
                                      if (classData['mode'] != null) {
                                        String modeStr = classData['mode'].toString();
                                        if (modeStr == "1") classStatus = "Live";
                                        else if (modeStr == "2") classStatus = "Over";
                                      }

                                       return GestureDetector(
                                         onTap: () {
                                           if (classStatus == "Over") {
                                             Navigator.push(
                                               context,
                                               MaterialPageRoute(
                                                 builder: (context) => AttendanceReportPage(
                                                   lectureId: classData['lecture_id'],
                                                   lectureName: classData['lecture_name'] ?? 'Class',
                                                 ),
                                               ),
                                             ).then((_) => _loadLectures());
                                           }
                                         },
                                         child: ClassTile(
                                           className: classData['lecture_name'] ?? 'No Title',
                                           creatorName: classData['faculty_name'] ?? 'Faculty',
                                           classType: classStatus,
                                         ),
                                       );
                                    },
                                  ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      drawer: Drawer(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              children: [
                DrawerHeader(
                  child: CircleAvatar(
                    radius: 50,
                    backgroundColor: Colors.grey,
                    child: Icon(Icons.person, size: 50, color: Colors.white),
                  ),
                ),
                 Text(
                  _userName ?? "Faculty",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                ),
                const SizedBox(height: 30),
                GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(context, '/profile');
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.person_2, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      const SizedBox(width: 8),
                      Text(
                        "Profile",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                          color: Theme.of(context).colorScheme.inversePrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                GestureDetector(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.account_box, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      const SizedBox(width: 8),
                      Text(
                        "Account",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                          color: Theme.of(context).colorScheme.inversePrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                GestureDetector(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.settings, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      const SizedBox(width: 8),
                      Text(
                        "Settings",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                          color: Theme.of(context).colorScheme.inversePrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                 GestureDetector(
                  onTap: () async {
                    await _sessionService.clearSession();
                    if (mounted) {
                      Navigator.pushNamedAndRemoveUntil(context, '/login_role', (route) => false);
                    }
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.logout, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      const SizedBox(width: 8),
                      Text(
                        "Logout",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                          color: Theme.of(context).colorScheme.inversePrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ClassTile Widget
class ClassTile extends StatelessWidget {
  final String className;
  final String creatorName;
  final String classType; // Live | Recorded | Over

  const ClassTile({
    super.key,
    required this.className,
    required this.creatorName,
    required this.classType,
  });

  Color _getStatusColor(BuildContext context) {
    switch (classType) {
      case "Live":
        return Colors.green;
      case "Recorded":
        return Colors.orange;
      case "Over":
        return Colors.red;
      default:
        return Theme.of(context).colorScheme.inversePrimary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Theme.of(context).colorScheme.secondary,
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        title: Text(
          className,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.inversePrimary,
          ),
        ),
        subtitle: Text(
          "By $creatorName",
          style: TextStyle(
            color: Theme.of(context).colorScheme.inversePrimary.withOpacity(0.7),
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _getStatusColor(context).withOpacity(0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            classType,
            style: TextStyle(
              color: _getStatusColor(context),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

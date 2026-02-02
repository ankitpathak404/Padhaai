import 'package:flutter/material.dart';
import 'dart:async';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'package:sihapp/components/homeCard.dart';
import 'package:sihapp/pages/CoursesPage.dart';
import 'package:sihapp/services/mysql_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sihapp/services/session_service.dart';
import 'JoinClassRoomPage.dart';

class StudentHomePage extends StatefulWidget {
  const StudentHomePage({super.key});

  @override
  State<StudentHomePage> createState() => _StudentHomePageState();
}

class _StudentHomePageState extends State<StudentHomePage> {
  final MySQLService _mysqlService = MySQLService();
  final SessionService _sessionService = SessionService();
  String? _studentId;
  String? _userName;
  late RealtimeChannel _updateChannel;
  Timer? _refreshTimer;
  
  late Future<List<Map<String, dynamic>>> _lecturesFuture;

  @override
  void initState() {
    super.initState();
    _lecturesFuture = Future.value([]); // Prevents LateInitializationError
    _loadSession();
    _setupRealtimeListener();
    _startPeriodicRefresh();
  }

  Future<void> _loadSession() async {
    final session = await _sessionService.getSession();
    setState(() {
      _studentId = session['userId'];
      _userName = session['userName'];
    });
    if (_studentId != null) {
      _refreshLectures();
    }
  }

  void _startPeriodicRefresh() {
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      debugPrint("Periodic refresh triggered");
      _refreshLectures();
    });
  }

  void _setupRealtimeListener() {
    _updateChannel = Supabase.instance.client.channel('global_updates');
    _updateChannel.onBroadcast(
      event: 'refresh_lectures',
      callback: (payload) {
        debugPrint("Received real-time refresh signal");
        _refreshLectures();
      },
    ).subscribe();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    Supabase.instance.client.removeChannel(_updateChannel);
    super.dispose();
  }

  Future<void> _refreshLectures() async {
    if (_studentId == null) return;
    setState(() {
      _lecturesFuture = _mysqlService.fetchStudentLectures(_studentId!);
    });
  }

  void onTapRecorded() => Navigator.pushNamed(context, '/downloading');
  // Pass the actual lecture details to the classroom page if needed
  void onTapJoinRoom(String roomId, bool animateHistory) {
    if (roomId == "LIVE_CHALK") {
      _showPinDialog(animateHistory);
      return;
    }

     Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ClassroomPage(
          roomId: roomId,
          username: _studentId ?? "Student",
          animateHistory: animateHistory,
        ),
      ),
    ).then((_) => _refreshLectures());
  }

  void _showPinDialog(bool animateHistory) {
    final TextEditingController pinController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Join AI Session"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("Enter the 6-digit PIN from the faculty's board."),
            const SizedBox(height: 16),
            TextField(
              controller: pinController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 8),
              maxLength: 6,
              decoration: InputDecoration(
                hintText: "000000",
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () {
              final pin = pinController.text.trim();
              if (pin.length == 6) {
                Navigator.pop(context);
                _joinWithPin(pin, animateHistory);
              }
            },
            child: const Text("Join Board"),
          ),
        ],
      ),
    );
  }

  void _joinWithPin(String pin, bool animateHistory) {
     Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ClassroomPage(
          roomId: "LIVE_CHALK",
          username: _studentId ?? "Student",
          animateHistory: animateHistory,
          roomPin: pin,
        ),
      ),
    ).then((_) => _refreshLectures());
  }
  
  void onTapCourses() => Navigator.push(
    context, 
    MaterialPageRoute(builder: (context) => const CoursesPage())
  ).then((_) => _refreshLectures());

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
        onRefresh: _refreshLectures,
        child: Stack(
          children: [
          // ✅ Fixed Lottie animation background
          SizedBox(
            width: screenWidth,
            height: 300,
            child: Lottie.asset(
              'assets/STUDENT.json',
              fit: BoxFit.cover,
            ),
          ),

          // ✅ Scrollable content that flows over the animation
          SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 300), // Push content below the animation

                // White container for scrolling content
                Container(
                  width: double.infinity,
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
                        onTapRecorded: onTapRecorded,
                        // onTapNewRoom: null, // Student cannot create rooms
                        onTapJoinRoom: () {
                           // Generic join room for live AI feed
                           onTapJoinRoom("LIVE_CHALK", false);
                        },
                        onTapCourses: onTapCourses,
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
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: _lecturesFuture,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting) {
                             return const Center(child: CircularProgressIndicator());
                          }
                          if (snapshot.hasError) {
                            return Center(child: Text('Error: ${snapshot.error}'));
                          }
                          if (_studentId == null) {
                            return const Center(child: Text("Initializing session..."));
                          }

                          final lectures = snapshot.data ?? [];
                          
                          if (lectures.isEmpty) {
                             return const Padding(
                               padding: EdgeInsets.all(20.0),
                               child: Text("No upcoming classes."),
                             );
                          }

                          return ListView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            shrinkWrap: true,
                            itemCount: lectures.length,
                            itemBuilder: (context, index) {
                              final lecture = lectures[index];
                              
                              // Map numeric mode to String labels
                              String classStatus = "Recorded";
                              if (lecture['mode'] != null) {
                                String modeStr = lecture['mode'].toString();
                                if (modeStr == "1") classStatus = "Live";
                                else if (modeStr == "2") classStatus = "Over";
                              }

                              final courseName = lecture['course_name'] ?? '';
                              final lectureName = lecture['lecture_name'] ?? 'Unknown Class';
                              final displayName = courseName.isNotEmpty ? "$courseName : $lectureName" : lectureName;

                              // Format Date/Time for display
                              final dateStr = lecture['date'] ?? '';
                              final scheduledTime = lecture['scheduled_time'];
                              String displayTime = dateStr;
                              if (scheduledTime != null) {
                                try {
                                  final dt = DateTime.parse(scheduledTime);
                                  displayTime = "${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}";
                                } catch (e) {
                                  displayTime = scheduledTime; // Fallback
                                }
                              }

                              return GestureDetector(
                               onTap: () {
                                    // Live classes (mode 1) should NOT animate history
                                    bool isLive = lecture['mode']?.toString() == "1";
                                    onTapJoinRoom(lecture['lecture_id'], !isLive);
                                 },
                                child: ClassTile(
                                  className: displayName,
                                  creatorName: lecture['faculty_name'] ?? 'Unknown Faculty',
                                  classType: classStatus,
                                  lectureTime: displayTime,
                                ),
                              );
                            },
                          );
                        }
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
                  _userName ?? "Student",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                ),



                SizedBox(height: 30),
                GestureDetector(
                  onTap: (){
                    Navigator.pushNamed(context, '/profile');
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.person_2, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      SizedBox(width: 8),
                      Text("Profile", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Theme.of(context).colorScheme.inversePrimary)),
                    ],
                  ),
                ),
                SizedBox(height: 30),
                GestureDetector(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.account_box, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      SizedBox(width: 8),
                      Text("Account", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Theme.of(context).colorScheme.inversePrimary)),
                    ],
                  ),
                ),

                SizedBox(height: 30),
                GestureDetector(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.settings, size: 20, color: Theme.of(context).colorScheme.inversePrimary),
                      SizedBox(width: 8),
                      Text("Settings", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Theme.of(context).colorScheme.inversePrimary)),
                    ],
                  ),
                ),
                SizedBox(height: 30),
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
                      SizedBox(width: 8),
                      Text("Logout", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color:Theme.of(context).colorScheme.inversePrimary)),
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

/// ✅ ClassTile Widget
class ClassTile extends StatelessWidget {
  final String className;
  final String creatorName;
  final String classType; // Live | Recorded | Over
  final String lectureTime;

  const ClassTile({
    super.key,
    required this.className,
    required this.creatorName,
    required this.classType,
    required this.lectureTime,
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
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "By $creatorName",
              style: TextStyle(
                color: Theme.of(context).colorScheme.inversePrimary.withOpacity(0.7),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.calendar_month, 
                  size: 14, 
                  color: Theme.of(context).colorScheme.inversePrimary.withOpacity(0.5)
                ),
                const SizedBox(width: 4),
                Text(
                  lectureTime,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.inversePrimary.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ],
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

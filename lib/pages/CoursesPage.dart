import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sihapp/services/mysql_service.dart';
import 'package:sihapp/services/session_service.dart';

class CoursesPage extends StatefulWidget {
  const CoursesPage({super.key});

  @override
  State<CoursesPage> createState() => _CoursesPageState();
}

class _CoursesPageState extends State<CoursesPage> {
  final MySQLService _mysqlService = MySQLService();
  final SessionService _sessionService = SessionService();
  String? _studentId;
  
  // Future that fetches the list of *courses* the student is enrolled in
  late Future<List<Map<String, dynamic>>> _enrolledCoursesFuture;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    final session = await _sessionService.getSession();
    setState(() {
      _studentId = session['userId'];
    });
    if (_studentId != null) {
      _enrolledCoursesFuture = _mysqlService.fetchEnrolledCourses(_studentId!);
    }
  }

  Future<void> _joinCourse(String courseId) async {
    if (courseId.trim().isEmpty) return;

    try {
      // Check if course exists
      final bool isValid = await _mysqlService.isCourseValid(courseId);

      if (!isValid) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invalid Course ID. Course does not exist.')),
          );
        }
        return;
      }

      // Join the course via backend
      if (_studentId == null) return;
      final response = await _mysqlService.joinCourse(_studentId!, courseId);

      if (mounted) {
        if (response.containsKey('error')) {
          // Show backend error
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${response['error']}')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Successfully joined course!')),
          );
          Navigator.pop(context); // Close dialog

          // Refresh list
          setState(() {
            _enrolledCoursesFuture = _mysqlService.fetchEnrolledCourses(_studentId!);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error joining course: ${e.toString()}')),
        );
      }
    }
  }

  void _showJoinDialog() {
    final TextEditingController _controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Join Course'),
          content: TextField(
            controller: _controller,
            decoration: const InputDecoration(
              hintText: 'Enter Course ID',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => _joinCourse(_controller.text),
              style: ElevatedButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Join'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: Text(
          "My Courses",
          style: GoogleFonts.roboto(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: _studentId == null 
        ? const Center(child: CircularProgressIndicator())
        : FutureBuilder<List<Map<String, dynamic>>>(
        future: _enrolledCoursesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final courses = snapshot.data ?? [];

          if (courses.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.class_outlined, size: 80, color: Colors.grey),
                  SizedBox(height: 20),
                  Text(
                    "You haven't joined any courses yet.",
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: courses.length,
            itemBuilder: (context, index) {
              final course = courses[index];
              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context).primaryColor.withOpacity(0.2),
                    child: Icon(Icons.book, color: Theme.of(context).primaryColor),
                  ),
                  title: Text(
                    course['course_name'] ?? 'Unnamed Course',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    "Duration: ${course['course_duration'] ?? 'N/A'}",
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showJoinDialog,
        icon: const Icon(Icons.add),
        label: const Text('Join Course', style: TextStyle(color: Colors.white)),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
    );
  }
}

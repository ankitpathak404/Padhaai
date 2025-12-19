import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FacultyCoursesPage extends StatefulWidget {
  const FacultyCoursesPage({super.key});

  @override
  State<FacultyCoursesPage> createState() => _FacultyCoursesPageState();
}

class _FacultyCoursesPageState extends State<FacultyCoursesPage> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController durationController = TextEditingController();

  late Future<List<Map<String, dynamic>>> _coursesFuture;

  @override
  void initState() {
    super.initState();
    _coursesFuture = _fetchCourses();
  }

  Future<List<Map<String, dynamic>>> _fetchCourses() async {
    final response = await Supabase.instance.client.from('courses').select();
    return List<Map<String, dynamic>>.from(response);
  }

  // Generate a random Course ID
  String _generateCourseId() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    Random rnd = Random();
    String randomStr = String.fromCharCodes(Iterable.generate(
        6, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));
    return 'CRS-$randomStr';
  }

  Future<void> _addCourse() async {
    if (nameController.text.isNotEmpty && durationController.text.isNotEmpty) {
      final courseName = nameController.text;
      final courseDuration = durationController.text;
      final courseId = _generateCourseId();

      try {
        await Supabase.instance.client.from('courses').insert({
          'course_id': courseId,
          'course_name': courseName,
          'course_duration': courseDuration,
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Course created successfully!')),
          );
          // Refresh the list
          setState(() {
            _coursesFuture = _fetchCourses();
          });
          
           nameController.clear();
          durationController.clear();
          Navigator.pop(context); // Close dialog
        }
      } catch (e) {
         if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error creating course: $e')),
          );
        }
      }
    }
  }

  void _showAddCourseDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Create New Course"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: "Course Name",
                  hintText: "e.g. Advanced Mathematics",
                ),
              ),
              SizedBox(height: 10),
              TextField(
                controller: durationController,
                decoration: InputDecoration(
                  labelText: "Duration",
                  hintText: "e.g. 10 Weeks",
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                nameController.clear();
                durationController.clear();
              },
              child: Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: _addCourse,
              child: Text("Create"),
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
          "Manage Courses",
          style: GoogleFonts.roboto(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _coursesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
             return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
             return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                   Icon(Icons.library_books, size: 80, color: Colors.grey),
                  SizedBox(height: 20),
                  Text(
                    "No courses created yet.",
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          final courses = snapshot.data!;

          return ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: courses.length,
              itemBuilder: (context, index) {
                final course = courses[index];
                return Card(
                  margin: EdgeInsets.only(bottom: 16),
                   color: Theme.of(context).colorScheme.secondary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: EdgeInsets.all(16),
                    title: Text(
                      course['course_name'] ?? 'Unknown',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold,  color: Theme.of(context).colorScheme.inversePrimary),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: 5),
                        Text("Duration: ${course['course_duration'] ?? 'N/A'}", style: TextStyle(color: Theme.of(context).colorScheme.inversePrimary.withOpacity(0.7))),
                        SizedBox(height: 5),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: course['course_id'] ?? ''));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Course ID copied to clipboard"),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                          child: Row(
                            children: [
                              Text(
                                "ID: ${course['course_id']}",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.copy, size: 16, color: Theme.of(context).colorScheme.primary),
                            ],
                          ),
                        ),
                      ],
                    ),
                    trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  ),
                );
              },
            );
        }
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddCourseDialog,
        icon: Icon(Icons.add),
        label: Text("Create Course"),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
         foregroundColor: Theme.of(context).colorScheme.secondary,
      ),
    );
  }
}

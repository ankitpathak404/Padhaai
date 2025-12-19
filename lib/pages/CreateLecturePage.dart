import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sihapp/pages/NewClassroomPage.dart';
import 'dart:math';

class CreateLecturePage extends StatefulWidget {
  const CreateLecturePage({super.key});

  @override
  State<CreateLecturePage> createState() => _CreateLecturePageState();
}

class _CreateLecturePageState extends State<CreateLecturePage> {
  final TextEditingController lectureNameController = TextEditingController();
  final TextEditingController facultyNameController = TextEditingController();
  
  String? selectedCourseId;
  List<Map<String, dynamic>> courses = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchCourses();
  }

  Future<void> _fetchCourses() async {
    try {
      final response = await Supabase.instance.client.from('courses').select();
      setState(() {
        courses = List<Map<String, dynamic>>.from(response);
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching courses: $e');
      setState(() {
        isLoading = false;
      });
    }
  }

  String _generateLectureId() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    Random rnd = Random();
    String randomStr = String.fromCharCodes(Iterable.generate(
        6, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));
    return 'LEC-$randomStr';
  }

  Future<void> _startClass() async {
    if (lectureNameController.text.isEmpty || 
        facultyNameController.text.isEmpty || 
        selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all fields')),
      );
      return;
    }

    final lectureId = _generateLectureId();
    final today = DateTime.now().toIso8601String();

    try {
      await Supabase.instance.client.from('lectures').insert({
        'lecture_id': lectureId,
        'date': today,
        'faculty_name': facultyNameController.text,
        'mode': true, // Live
        'course_id': selectedCourseId,
      });

      if (mounted) {
        // Navigate to the actual classroom
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => NewClassroomPage(
              roomId: lectureId,
              username: facultyNameController.text,
              serverUrl: 'wss://websocketboard.onrender.com', // Default
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error creating lecture: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primary,
      appBar: AppBar(
        title: Text(
          "Start New Class",
          style: GoogleFonts.roboto(
             color: Theme.of(context).colorScheme.inversePrimary,
             fontWeight: FontWeight.bold
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.inversePrimary),
      ),
      body: isLoading 
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                   Container(
                    padding: EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondary,
                      borderRadius: BorderRadius.circular(16)
                    ),
                    child: Column(
                      children: [
                        DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                        labelText: 'Select Course',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    value: selectedCourseId,
                    items: courses.map((course) {
                      return DropdownMenuItem<String>(
                        value: course['course_id'],
                        child: Text(course['course_name'] ?? 'Unknown Course'),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        selectedCourseId = value;
                      });
                    },
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: lectureNameController, // Note: Not strictly in DB schema but good for UI
                    decoration: InputDecoration(
                      labelText: 'Lecture Topic / Name',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: facultyNameController,
                    decoration: InputDecoration(
                      labelText: 'Faculty Name',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                      ],
                    ),
                   ),
                  
                  const SizedBox(height: 40),
                  ElevatedButton(
                    onPressed: _startClass,
                     style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Theme.of(context).colorScheme.inversePrimary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                    ),
                    child: Text(
                      "Start Live Class",
                      style: TextStyle(
                        fontSize: 18, 
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.secondary
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

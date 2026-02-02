import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sihapp/pages/NewClassroomPage.dart';
import 'package:sihapp/services/mysql_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sihapp/services/session_service.dart';
import 'dart:math';

class CreateLecturePage extends StatefulWidget {
  const CreateLecturePage({super.key});

  @override
  State<CreateLecturePage> createState() => _CreateLecturePageState();
}

class _CreateLecturePageState extends State<CreateLecturePage> {
  final MySQLService _mysqlService = MySQLService();
  final SessionService _sessionService = SessionService();
  final TextEditingController lectureNameController = TextEditingController();
  final TextEditingController facultyNameController = TextEditingController();
  
  String? _facultyId;
  String? selectedCourseId;
  List<Map<String, dynamic>> courses = [];
  bool isLoading = true;
  
  // Custom upload options for recorded lectures
  bool _uploadAfterEnd = true;
  DateTime? _customUploadTime;
  final TextEditingController _customTimeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSession();
    _fetchCourses();
  }

  Future<void> _loadSession() async {
    final session = await _sessionService.getSession();
    setState(() {
      _facultyId = session['userId'];
      facultyNameController.text = session['userName'] ?? '';
    });
    if (_facultyId != null) {
      _fetchCourses();
    }
  }

  Future<void> _fetchCourses() async {
    if (_facultyId == null) return;
    try {
      final response = await _mysqlService.fetchFacultyCourses(_facultyId!);
      setState(() {
        courses = response;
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

  bool _isLive = true;

  Future<void> _selectCustomTime() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (pickedDate != null) {
      if (!mounted) return;
      
      final TimeOfDay? pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (pickedTime != null) {
        setState(() {
          _customUploadTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
          _customTimeController.text = _formatDateTime(_customUploadTime!);
        });
      }
    }
  }

  String _formatDateTime(DateTime dt) {
    return "${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}";
  }

  String _formatDateTimeForMySQL(DateTime dt) {
    return "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:00";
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
    final today = DateTime.now().toIso8601String().split('T')[0]; // MySQL DATE format is YYYY-MM-DD

    try {
      await _mysqlService.addLecture({
        'lecture_id': lectureId,
        'date': today,
        'faculty_name': facultyNameController.text,
        'lecture_name': lectureNameController.text,
        'mode': _isLive ? 1 : 0, // 1 for Live, 0 for Recorded
        'upload_option': _isLive ? 'immediate' : (_uploadAfterEnd ? 'after_end' : 'scheduled'),
        'scheduled_time': (!_isLive && !_uploadAfterEnd && _customUploadTime != null) 
            ? _formatDateTimeForMySQL(_customUploadTime!) 
            : null,
        'course_id': selectedCourseId,
      });

      // Notify all users to refresh their lists
      await Supabase.instance.client.channel('global_updates').sendBroadcastMessage(
        event: 'refresh_lectures',
        payload: {},
      );

      if (mounted) {
        // Always navigate to the classroom so faculty can use strokes/canvas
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

        if (!_isLive) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Recorded session started')),
          );
        }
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
                    padding: const EdgeInsets.all(20),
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
                    controller: lectureNameController,
                    decoration: InputDecoration(
                      labelText: 'Lecture Topic / Name',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 20),
                   TextField(
                    controller: facultyNameController,
                    readOnly: true, // Auto-filled from session
                    decoration: InputDecoration(
                      labelText: 'Faculty Name',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      fillColor: Colors.grey.withOpacity(0.1),
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // LIVE / RECORDED TOGGLE
                  SwitchListTile(
                    title: Text(
                      _isLive ? "Live Lecture" : "Recorded Lecture",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.inversePrimary
                      ),
                    ),
                    subtitle: Text(_isLive ? "Students can join in real-time" : "Lecture will be marked as recorded"),
                    value: _isLive,
                    secondary: Icon(
                      _isLive ? Icons.live_tv : Icons.video_library,
                      color: _isLive ? Colors.red : Colors.blue,
                    ),
                    onChanged: (bool value) {
                      setState(() {
                        _isLive = value;
                      });
                    },
                  ),

                  // UPLOAD OPTIONS FOR RECORDED LECTURES
                  if (!_isLive) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        "Upload Scheduling",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.inversePrimary
                        ),
                      ),
                    ),
                    RadioListTile<bool>(
                      title: const Text("Just after lecture ends"),
                      value: true,
                      groupValue: _uploadAfterEnd,
                      onChanged: (val) {
                        setState(() => _uploadAfterEnd = val!);
                      },
                    ),
                    RadioListTile<bool>(
                      title: const Text("Scheduled custom time"),
                      value: false,
                      groupValue: _uploadAfterEnd,
                      onChanged: (val) {
                        setState(() => _uploadAfterEnd = val!);
                      },
                    ),
                    if (!_uploadAfterEnd) 
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                        child: GestureDetector(
                          onTap: _selectCustomTime,
                          child: AbsorbPointer(
                            child: TextField(
                              controller: _customTimeController,
                              readOnly: true,
                              decoration: InputDecoration(
                                labelText: 'Pick Upload Time',
                                suffixIcon: const Icon(Icons.calendar_today),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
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
                      _isLive ? "Start Live Class" : "Create Recorded Lecture",
                      style: TextStyle(
                        fontSize: 18, 
                        fontWeight: FontWeight.bold,
                        color: Colors.white
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/mysql_service.dart';

class AttendanceReportPage extends StatefulWidget {
  final String lectureId;
  final String lectureName;

  const AttendanceReportPage({
    super.key,
    required this.lectureId,
    required this.lectureName,
  });

  @override
  State<AttendanceReportPage> createState() => _AttendanceReportPageState();
}

class _AttendanceReportPageState extends State<AttendanceReportPage> {
  final MySQLService _mysqlService = MySQLService();
  bool _isLoading = true;
  List<Map<String, dynamic>> _attendanceData = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchReport();
  }

  Future<void> _fetchReport() async {
    try {
      final data = await _mysqlService.fetchAttendanceReport(widget.lectureId);
      setState(() {
        _attendanceData = data;
        _isLoading = false;
      });
      if (data.isNotEmpty) {
        debugPrint("AttendanceReport: First record: ${data[0]}");
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primary,
      appBar: AppBar(
        title: Text(
          "Attendance Report",
          style: GoogleFonts.roboto(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Header Stats
          Container(
            padding: const EdgeInsets.all(20),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.blue.shade900, Colors.blue.shade600],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.lectureName,
                  style: GoogleFonts.roboto(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.people, color: Colors.white70, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      "Total Students: ${_attendanceData.length}",
                      style: const TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.pin_drop, color: Colors.white70, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      "ID: ${widget.lectureId}",
                      style: const TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // List area
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(30),
                  topRight: Radius.circular(30),
                ),
              ),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                      ? Center(child: Text("Error: $_errorMessage"))
                      : _attendanceData.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.person_off_outlined, size: 60, color: Colors.grey),
                                  const SizedBox(height: 16),
                                  Text("No students attended this session", style: TextStyle(color: Colors.grey)),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                              itemCount: _attendanceData.length,
                              itemBuilder: (context, index) {
                                final student = _attendanceData[index];
                                final duration = student['duration_minutes'] ?? 0;
                                
                                return Card(
                                  elevation: 0,
                                  color: Theme.of(context).colorScheme.secondary,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    leading: CircleAvatar(
                                      backgroundColor: Colors.blue.shade100,
                                      child: Text(
                                        (student['name'] != null && student['name'].toString().isNotEmpty)
                                            ? student['name'][0].toUpperCase()
                                            : (student['email'] != null && student['email'].toString().isNotEmpty)
                                                ? student['email'][0].toUpperCase()
                                                : '?',
                                        style: TextStyle(color: Colors.blue.shade900, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    title: Text(
                                      (student['name'] != null && student['name'].toString().isNotEmpty)
                                          ? student['name']
                                          : 'Unknown Student',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(student['email'] ?? 'No email'),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (student['quiz_score'] != null)
                                          Padding(
                                            padding: const EdgeInsets.only(right: 16.0),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  "${student['quiz_score']}/${student['total_questions']}",
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.blue,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                                const Text("Score", style: TextStyle(fontSize: 10, color: Colors.grey)),
                                              ],
                                            ),
                                          ),
                                        Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              duration >= 60 
                                                  ? "${(duration / 60).floor()}m ${duration % 60}s"
                                                  : "${duration}s",
                                              style: TextStyle(
                                                color: duration > 30 ? Colors.green : Colors.orange,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16,
                                              ),
                                            ),
                                            const Text("Stayed", style: TextStyle(fontSize: 10, color: Colors.grey)),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
    );
  }
}

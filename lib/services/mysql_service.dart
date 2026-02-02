import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart';

class MySQLService {
  static final MySQLService _instance = MySQLService._internal();
  factory MySQLService() => _instance;
  MySQLService._internal();

  // For Chrome/Localhost: http://localhost/dbms/api.php
  // For Mobile Emulator: http://10.0.2.2/dbms/api.php
  // For Real Device: Use your PC's local IP (e.g., http://192.168.1.5/dbms/api.php)
  final String _baseUrl = 'http://10.141.192.60/dbms/api.php';

  // ==================== COURSES ====================

  // Fetch all courses (admin/student view)
  Future<List<Map<String, dynamic>>> fetchCourses() async {
    final response = await http.get(Uri.parse('$_baseUrl?action=fetchCourses'));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is List) {
        return List<Map<String, dynamic>>.from(decoded);
      } else if (decoded is Map) {
        if (decoded.containsKey('error')) throw Exception(decoded['error']);
        return [];
      }
    }
    throw Exception('Failed to load courses');
  }

  // Fetch courses of a specific faculty
  Future<List<Map<String, dynamic>>> fetchFacultyCourses(String facultyId) async {
    final response = await http.get(Uri.parse('$_baseUrl?action=fetchFacultyCourses&faculty_id=$facultyId'));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is List) {
        return List<Map<String, dynamic>>.from(decoded);
      } else if (decoded is Map) {
        if (decoded.containsKey('error')) throw Exception(decoded['error']);
        return [];
      }
    }
    throw Exception('Failed to load faculty courses');
  }

  // Add course with optional faculty ID
  Future<void> addCourse(String id, String name, String duration, {String? facultyId}) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'addCourse',
        'course_id': id,
        'course_name': name,
        'course_duration': duration,
        if (facultyId != null) 'faculty_id': facultyId,
      },
    );
    if (response.statusCode != 200 || json.decode(response.body).containsKey('error')) {
      throw Exception('Failed to add course: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> login(String email, String password, String type) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'login',
        'email': email,
        'password': password,
        'type': type,
      },
    );
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw Exception('Failed to login: ${response.body}');
  }

  // ==================== STUDENTS & ENROLLMENT ====================

  Future<List<Map<String, dynamic>>> fetchEnrolledCourses(String studentId) async {
    final response = await http.get(Uri.parse('$_baseUrl?action=fetchEnrolledCourses&student_id=$studentId'));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is List) {
        return List<Map<String, dynamic>>.from(decoded);
      } else if (decoded is Map) {
        if (decoded.containsKey('error')) throw Exception(decoded['error']);
        return [];
      }
    }
    throw Exception('Failed to load enrolled courses');
  }

  Future<Map<String, dynamic>> joinCourse(String studentId, String courseId) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'joinCourse',
        'student_id': studentId,
        'course_id': courseId,
      },
    );
    if (response.statusCode == 200) {
      return json.decode(response.body); // success or error
    }
    throw Exception('Failed to join course: ${response.body}');
  }

  Future<bool> isCourseValid(String courseId) async {
    final response = await http.get(Uri.parse('$_baseUrl?action=isCourseValid&course_id=$courseId'));
    if (response.statusCode == 200) {
      return json.decode(response.body)['valid'] ?? false;
    }
    return false;
  }

  Future<Map<String, dynamic>> registerStudent({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? cgpa,
    int? semester,
  }) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'registerStudent',
        'name': name,
        'email': email,
        'password': password,
        if (phone != null) 'phone': phone,
        if (cgpa != null) 'cgpa': cgpa,
        if (semester != null) 'semester': semester.toString(),
        'student_id': 'STU_${DateTime.now().millisecondsSinceEpoch}',
      },
    );
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw Exception('Failed to register student: ${response.body}');
  }

  // ==================== LECTURES ====================

  Future<List<Map<String, dynamic>>> fetchStudentLectures(String studentId) async {
    final response = await http.get(Uri.parse('$_baseUrl?action=fetchStudentLectures&student_id=$studentId'));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is List) {
        return List<Map<String, dynamic>>.from(decoded);
      } else if (decoded is Map) {
        if (decoded.containsKey('error')) throw Exception(decoded['error']);
        return [];
      }
    }
    throw Exception('Failed to load lectures');
  }

  Future<void> addLecture(Map<String, dynamic> data) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'addLecture',
        'lecture_id': data['lecture_id'],
        'date': data['date'],
        'faculty_name': data['faculty_name'],
        'mode': data['mode'].toString(),
        'course_id': data['course_id'],
        'lecture_name': data['lecture_name'],
        if (data['upload_option'] != null) 'upload_option': data['upload_option'],
        if (data['scheduled_time'] != null) 'scheduled_time': data['scheduled_time'],
      },
    );
    if (response.statusCode != 200) {
      debugPrint('Error status: ${response.statusCode}');
      debugPrint('Error body: ${response.body}');
      throw Exception('Failed to add lecture: ${response.body}');
    }
    
    try {
      final decoded = json.decode(response.body);
      if (decoded.containsKey('error')) {
        debugPrint('Backend error: ${decoded['error']}');
        throw Exception(decoded['error']);
      }
    } catch (e) {
      debugPrint('Raw response (not JSON): ${response.body}');
      rethrow;
    }
  }

  // ==================== FACULTY ====================

  Future<Map<String, dynamic>> registerFaculty({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? qualification,
    int? experienceYears,
    String? specialization,
  }) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'registerFaculty',
        'faculty_name': name,
        'email': email,
        'password': password,
        if (phone != null) 'phone': phone,
        if (qualification != null) 'qualification': qualification,
        if (experienceYears != null) 'experience_years': experienceYears.toString(),
        if (specialization != null) 'specialization': specialization,
      },
    );
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw Exception('Failed to register faculty: ${response.body}');
  }

  Future<List<Map<String, dynamic>>> fetchFacultyLectures(String facultyId) async {
    final response = await http.get(Uri.parse('$_baseUrl?action=fetchFacultyLectures&faculty_id=$facultyId'));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is List) {
        return List<Map<String, dynamic>>.from(decoded);
      } else if (decoded is Map) {
        // If it's a map, it might be an error or a message like {"message": "No lectures found"}
        if (decoded.containsKey('error')) {
          throw Exception(decoded['error']);
        }
        // If there's no error but it's a map, it's not a list of lectures
        return [];
      }
    }
    throw Exception('Failed to load faculty lectures');
  }

  Future<void> addLectureImage(String lectureId, String imageUrl) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'addLectureImage',
        'lecture_id': lectureId,
        'image_url': imageUrl,
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to add lecture image');
    }
  }

  Future<List<String>> fetchLectureImages(String lectureId) async {
    final url = Uri.parse(_baseUrl).replace(queryParameters: {
      'action': 'fetchLectureImages',
      'lecture_id': lectureId,
    });
    final response = await http.get(url);
    
    debugPrint("MySQLService: fetchLectureImages response: ${response.body}");

    if (response.statusCode == 200) {
      try {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => item['image_url'].toString()).toList();
      } catch (e) {
        debugPrint("MySQLService: Failed to parse fetchLectureImages: ${response.body}");
        rethrow;
      }
    } else {
      throw Exception('Failed to fetch lecture images: ${response.body}');
    }
  }

  Future<void> endLecture(String lectureId) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      body: {
        'action': 'endLecture',
        'lecture_id': lectureId,
      },
    );

    debugPrint("MySQLService: endLecture response: ${response.body}");

    if (response.statusCode == 200) {
      try {
        final decoded = json.decode(response.body);
        if (decoded.containsKey('error')) {
          throw Exception(decoded['error']);
        }
      } catch (e) {
        debugPrint("MySQLService: Failed to parse endLecture: ${response.body}");
        rethrow;
      }
    } else {
      throw Exception('Failed to end lecture: ${response.body}');
    }
  }

  Future<int?> logAttendanceJoin(String lectureId, String studentId) async {
    final response = await http.post(Uri.parse(_baseUrl), body: {
      'action': 'logAttendanceJoin',
      'lecture_id': lectureId,
      'student_id': studentId,
    });
    
    try {
      final data = json.decode(response.body);
      if (data.containsKey('error')) throw Exception(data['error']);
      return data['id'];
    } catch (e) {
      debugPrint("MySQLService: logAttendanceJoin error: ${response.body}");
      return null;
    }
  }

  Future<void> logAttendanceLeave(int attendanceId) async {
    await http.post(Uri.parse(_baseUrl), body: {
      'action': 'logAttendanceLeave',
      'attendance_id': attendanceId.toString(),
    });
  }

  Future<void> updateQuizScore(int attendanceId, int score, int total) async {
    final response = await http.post(Uri.parse(_baseUrl), body: {
      'action': 'updateQuizScore',
      'attendance_id': attendanceId.toString(),
      'score': score.toString(),
      'total_questions': total.toString(),
    });
    
    debugPrint("MySQLService: updateQuizScore response: ${response.body}");
    
    if (response.statusCode != 200) {
      throw Exception('Failed to update quiz score: ${response.body}');
    }
  }

  Future<List<Map<String, dynamic>>> fetchAttendanceReport(String lectureId) async {
    final response = await http.get(Uri.parse('$_baseUrl?action=fetchAttendanceReport&lecture_id=$lectureId'));
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(json.decode(response.body));
    }
    throw Exception('Failed to fetch attendance report');
  }

  Future<void> close() async {
    // No connection to close for HTTP
  }
}

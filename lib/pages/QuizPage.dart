import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/mistral_service.dart';
import '../services/mysql_service.dart';

class QuizPage extends StatefulWidget {
  final List<Map<String, dynamic>> quizData;
  final String lectureName;
  final int? attendanceId;

  const QuizPage({
    super.key,
    required this.quizData,
    required this.lectureName,
    this.attendanceId,
  });

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  final MySQLService _mysqlService = MySQLService();
  int _currentIndex = 0;
  int _score = 0;
  String? _selectedOption;
  bool _isAnswered = false;

  void _nextQuestion() {
    if (_selectedOption == widget.quizData[_currentIndex]['answer']) {
      _score++;
    }

    if (_currentIndex < widget.quizData.length - 1) {
      setState(() {
        _currentIndex++;
        _selectedOption = null;
        _isAnswered = false;
      });
    } else {
      _showResult();
    }
  }

  void _showResult() {
    // Submit score if we have an attendance ID
    if (widget.attendanceId != null) {
      _mysqlService.updateQuizScore(
        widget.attendanceId!, 
        _score, 
        widget.quizData.length
      );
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text("Lecture Completed!", style: GoogleFonts.roboto(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.stars, color: Colors.orange, size: 60),
            const SizedBox(height: 16),
            Text("You scored $_score out of ${widget.quizData.length}"),
            const SizedBox(height: 8),
            const Text("Great effort in today's class!"),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop(); // dialog
              Navigator.of(context).pop(); // return home
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
            child: const Text("Go Home", style: TextStyle(color: Colors.white)),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final question = widget.quizData[_currentIndex];
    final options = List<String>.from(question['options']);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text("Post-Lecture Quiz", style: GoogleFonts.roboto(fontWeight: FontWeight.bold)),
        automaticallyImplyLeading: false,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
             LinearProgressIndicator(
              value: (_currentIndex + 1) / widget.quizData.length,
              backgroundColor: Colors.grey.shade200,
              color: Colors.blue,
            ),
            const SizedBox(height: 32),
            Text(
              "Question ${_currentIndex + 1}",
              style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Text(
              question['question'],
              style: GoogleFonts.roboto(fontSize: 22, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 32),
            ...options.map((option) => Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: InkWell(
                onTap: () {
                  if (!_isAnswered) {
                    setState(() {
                      _selectedOption = option;
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _selectedOption == option ? Colors.blue : Colors.grey.shade300,
                      width: 2,
                    ),
                    color: _selectedOption == option ? Colors.blue.withOpacity(0.05) : Colors.transparent,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedOption == option ? Colors.blue : Colors.grey.shade400,
                          ),
                        ),
                        child: _selectedOption == option 
                          ? const Center(child: Icon(Icons.check, size: 16, color: Colors.blue))
                          : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          option,
                          style: TextStyle(
                            fontSize: 16,
                            color: _selectedOption == option ? Colors.blue : Colors.black87,
                            fontWeight: _selectedOption == option ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )).toList(),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _selectedOption != null ? _nextQuestion : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  disabledBackgroundColor: Colors.grey.shade300,
                ),
                child: Text(
                  _currentIndex == widget.quizData.length - 1 ? "Finish" : "Next",
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sihapp/Canvas/Canvas.dart';
import 'package:sihapp/components/AskQuestion.dart';
import 'package:sihapp/components/MessageCard.dart';

import '../Canvas/CreatorCanvas.dart';
import '../Canvas/ReceiverCanvas.dart';
import '../components/MessagesModel.dart';
import '../services/mysql_service.dart';
import '../services/mistral_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
class NewClassroomPage extends StatefulWidget {
  final String roomId;
  final String username;
  final String serverUrl;

  const NewClassroomPage({
    super.key,
    required this.roomId,
    required this.username,
    required this.serverUrl,
  });

  @override
  State<NewClassroomPage> createState() => _ClassroomPageState();
}

class _ClassroomPageState extends State<NewClassroomPage> with SingleTickerProviderStateMixin {

  final MySQLService _mysqlService = MySQLService();
  final MistralService _mistralService = MistralService();
  final GlobalKey<dynamic> _canvasKey = GlobalKey();

  Future<void> _endLecture() async {
    // Show confirmation dialog
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("End Lecture?"),
        content: const Text("This will mark the lecture as completed and stop the session."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("End"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        // 1. Show loading/processing state for Faculty
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 16),
                Text(
                  "Generating AI Quiz for Students...",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        );

        // 2. Fetch images used and generate quiz
        final images = await _mysqlService.fetchLectureImages(widget.roomId);
        final quiz = await _mistralService.generateQuiz(images);

        // 3. Broadcast Quiz Data to all students
        final dynamic canvasState = _canvasKey.currentState;
        if (canvasState != null) {
          debugPrint("Faculty: Broadcasting quiz to students");
          canvasState.broadcastQuiz(quiz);
        }

        // 4. Update DB and close room
        await _mysqlService.endLecture(widget.roomId);

        // 5. Notify home pages
        await Supabase.instance.client.channel('global_updates').sendBroadcastMessage(
          event: 'refresh_lectures',
          payload: {},
        );
        
        if (mounted) {
          Navigator.pop(context); // Remove loading dialog
          Navigator.pop(context); // Go back home
        }
      } catch (e) {
        if (mounted) {
          Navigator.pop(context); // Remove loading if failed
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error generating quiz: $e")),
          );
        }
      }
    }
  }

  void onTapRecored() async {}

  void onTapNewRoom() async {}

  void onSendMessage() async {}
  bool _showMessagesOverlay = false;

  final List<Message> messages = [
    /*Message(text: "Hey, how are you?", isSent: false),
    Message(text: "I'm good, thanks! How about you?", isSent: true),
    Message(text: "Doing great. Working on a Flutter app 😃", isSent: false),
    Message(text: "That's awesome 🚀", isSent: true),*/
  ];

  void _handleSendMessage(String text) {
    setState(() {
      messages.insert(0, Message(text: text, isSent: true));
      // insert at 0 because your MessageList is reversed
    });
  }


  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery
        .of(context)
        .orientation;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: Theme
          .of(context)
          .colorScheme
          .primary,
      appBar: orientation == Orientation.portrait ? AppBar(
        title: Text(
          "SIH",
          style: GoogleFonts.roboto(
            color: Theme.of(context).colorScheme.inversePrimary,
            fontWeight: FontWeight.w900,
            fontSize: 25,
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: _endLecture,
            icon: const Icon(Icons.stop_circle, color: Colors.red),
            label: const Text("End", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ) : null,

      body: orientation == Orientation.portrait
          ? _buildPortraitLayout()
          : _buildLandscapeLayout(),
    );
  }

  /// Portrait Layout (same as now)
  Widget _buildPortraitLayout() {
    return SafeArea(
      child: Column(
        children: [
          // Drawing board stays fixed
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.3,
            child:CreatorCanvas(
              key: _canvasKey,
              roomId: widget.roomId, // Same room ID as creator
              username: widget.username,
              serverUrl: 'wss://websocketboard.onrender.com',
            )

          ),


          Expanded(
            child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(5.0),
              child: Container(

                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.red,
                      child: IconButton(
                        icon: const Icon(Icons.mic, color: Colors.white),
                        onPressed: () {
                          setState(() {
                            _showMessagesOverlay = !_showMessagesOverlay;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 40,),
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.green,
                      child: IconButton(
                        icon: const Icon(Icons.help, color: Colors.white,size: 25,),
                        onPressed: () {
                          // handle questions overlay here
                        },
                      ),
                    ),
                  ],
                ),
                margin: EdgeInsets.only(left: 12,right: 12),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color:Theme.of(context).colorScheme.secondary

                ),
              ),
            ),
            MessageList(messages: messages),


          ],
          )),

          // Input box sticks to bottom, moves up with keyboard
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: QuestionInput(onSendMessage: _handleSendMessage),
          ),]
          )
    );
  }



  /// Landscape Layout
  /// Landscape Layout - Fixed Canvas (No Scrolling)
  Widget _buildLandscapeLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left: Drawing board with overlay - Takes full screen height
        Expanded(
          flex: 4,
          child: SizedBox(
            height: MediaQuery
                .of(context)
                .size
                .height, // Full screen height
            width: double.infinity,
            child: Stack(
              children: [
                // Canvas fills all available space
                Positioned.fill(
                  child: CreatorCanvas(
                    key: _canvasKey,
                    roomId: widget.roomId, 
                    username: widget.username,
                    serverUrl: '',
                  ),
                ),

                // Overlay for messages (takes part of screen height)
                if (_showMessagesOverlay)
                  Align(
                    alignment: Alignment.topRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.5, // 50% width of canvas
                      heightFactor: 0.7, // 70% height of canvas
                      child: Container(
                        margin: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.95),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 8,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: MessageList(messages: messages),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Right: Circular buttons only
        Container(
          height: MediaQuery
              .of(context)
              .size
              .height, // Full screen height
          padding: const EdgeInsets.all(8.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            // Center buttons vertically
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: Colors.blue,
                child: IconButton(
                  icon: const Icon(Icons.message, color: Colors.white),
                  onPressed: () {
                    setState(() {
                      _showMessagesOverlay = !_showMessagesOverlay;
                    });
                  },
                ),
              ),
              const SizedBox(height: 20),

              CircleAvatar(
                radius: 20,
                backgroundColor: Colors.red,
                child: IconButton(
                  icon: const Icon(Icons.mic, color: Colors.white),
                  onPressed: () {
                    setState(() {
                      _showMessagesOverlay = !_showMessagesOverlay;
                    });
                  },
                ),
              ),
              const SizedBox(height: 20),
              CircleAvatar(
                radius: 20,
                backgroundColor: Colors.green,
                child: IconButton(
                  icon: const Icon(Icons.help, color: Colors.white),
                  onPressed: () {
                    // handle questions overlay here
                  },
                ),
              ),
              CircleAvatar(
                radius: 20,
                backgroundColor: Colors.red.shade900,
                child: IconButton(
                  icon: const Icon(Icons.power_settings_new, color: Colors.white),
                  onPressed: _endLecture,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }}
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sihapp/services/mysql_service.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

// Custom drawing data models
class DrawingPoint {
  final Offset point;
  final Paint paint;
  final int timestamp;

  DrawingPoint({
    required this.point,
    required this.paint,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'x': point.dx,
      'y': point.dy,
      'color': paint.color.value,
      'strokeWidth': paint.strokeWidth,
      'timestamp': timestamp,
    };
  }

  factory DrawingPoint.fromJson(Map<String, dynamic> json) {
    final paint = Paint()
      ..color = Color(json['color'] as int)
      ..strokeWidth = (json['strokeWidth'] as num).toDouble()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    return DrawingPoint(
      point: Offset(
        (json['x'] as num).toDouble(),
        (json['y'] as num).toDouble(),
      ),
      paint: paint,
      timestamp: json['timestamp'] as int,
    );
  }
}

class DrawingStroke {
  final List<DrawingPoint> points;
  final String id;
  final String senderId;
  final int startTime;

  DrawingStroke({
    required this.points,
    required this.id,
    required this.senderId,
    required this.startTime,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'senderId': senderId,
      'startTime': startTime,
      'points': points.map((p) => p.toJson()).toList(),
    };
  }

  factory DrawingStroke.fromJson(Map<String, dynamic> json) {
    return DrawingStroke(
      id: json['id'] as String,
      senderId: json['senderId'] as String,
      startTime: json['startTime'] as int,
      points: (json['points'] as List)
          .map((p) => DrawingPoint.fromJson(p as Map<String, dynamic>))
          .toList(),
    );
  }
}

// Custom Drawing Painter
class DrawingPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final DrawingStroke? currentStroke;
  final Map<String, DrawingStroke> remoteStrokes;

  DrawingPainter({
    required this.strokes,
    this.currentStroke,
    required this.remoteStrokes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw completed strokes
    for (final stroke in strokes) {
      _drawStroke(canvas, stroke);
    }

    // Draw remote strokes
    for (final remoteStroke in remoteStrokes.values) {
      _drawStroke(canvas, remoteStroke);
    }

    // Draw current stroke being drawn
    if (currentStroke != null && currentStroke!.points.isNotEmpty) {
      _drawStroke(canvas, currentStroke!);
    }
  }

  void _drawStroke(Canvas canvas, DrawingStroke stroke) {
    if (stroke.points.isEmpty) return;

    if (stroke.points.length == 1) {
      final point = stroke.points.first;
      canvas.drawCircle(point.point, point.paint.strokeWidth / 2, point.paint);
      return;
    }

    for (int i = 0; i < stroke.points.length - 1; i++) {
      final p1 = stroke.points[i];
      final p2 = stroke.points[i + 1];
      canvas.drawLine(p1.point, p2.point, p1.paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// Creator Canvas Widget using Supabase
class CreatorCanvas extends StatefulWidget {
  final String? roomId;
  final String? username;
  final String serverUrl; // Unused now, but kept for compatibility

  const CreatorCanvas({
    Key? key,
    this.roomId,
    this.username,
    this.serverUrl = '',
  }) : super(key: key);

  @override
  _CreatorCanvasState createState() => _CreatorCanvasState();
}

class _CreatorCanvasState extends State<CreatorCanvas> {
  // Supabase Channel
  late RealtimeChannel _channel;
  final MySQLService _mysqlService = MySQLService();
  final String _myClientId = Supabase.instance.client.auth.currentUser?.id ?? 
      'faculty_${DateTime.now().millisecondsSinceEpoch}';

  // Drawing state
  List<DrawingStroke> _completedStrokes = [];
  DrawingStroke? _currentStroke;
  Map<String, DrawingStroke> _remoteStrokes = {};
  Color _selectedColor = Colors.black;
  double _strokeWidth = 2.0;

  // Background State
  String? _backgroundImageUrl;
  bool _isPdf = false;
  int _currentPdfPage = 1;
  int _totalPdfPages = 0;
  final PdfViewerController _pdfViewerController = PdfViewerController();
  bool _isConnected = false;
  String _connectionStatus = 'Connecting...';
  final GlobalKey _canvasKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _connectSupabase();
  }

  void _connectSupabase() {
    final roomId = widget.roomId ?? 'default_room';
    
    // Create channel
    _channel = Supabase.instance.client.channel('room_$roomId');

    // Subscribe to Broadcast events
    _channel
        .onBroadcast(event: 'stroke', callback: (payload) {
          _handleRemoteStroke(payload);
        })
        .onBroadcast(event: 'stroke-complete', callback: (payload) {
           _handleRemoteStrokeComplete(payload);
        })
        .onBroadcast(event: 'clear-board', callback: (_) {
           setState(() {
            _completedStrokes.clear();
            _remoteStrokes.clear();
            _currentStroke = null;
          });
        })
        .onBroadcast(event: 'undo', callback: (_) {
           setState(() {
            if (_completedStrokes.isNotEmpty) {
              _completedStrokes.removeLast();
            }
          });
        })
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            setState(() {
              _isConnected = true;
              _connectionStatus = 'Connected (Live)';
            });
          } else if (status == RealtimeSubscribeStatus.closed) {
             setState(() {
              _isConnected = false;
              _connectionStatus = 'Disconnected';
            });
          }
        });
  }


  void _handleRemoteStroke(Map<String, dynamic> data) {
    if (!mounted) return;

    try {
      final point = DrawingPoint.fromJson(data);
      final strokeId = data['strokeId'] as String;
      final senderId = data['senderId'] as String;

      // Skip our own strokes
      if (senderId == _myClientId) return;

      setState(() {
        if (_remoteStrokes.containsKey(strokeId)) {
          _remoteStrokes[strokeId]!.points.add(point);
        } else {
          _remoteStrokes[strokeId] = DrawingStroke(
            id: strokeId,
            senderId: senderId,
            startTime: point.timestamp,
            points: [point],
          );
        }
      });
    } catch (e) {
      print('Error handling remote stroke: $e');
    }
  }

  void _handleRemoteStrokeComplete(Map<String, dynamic> data) {
    final strokeId = data['strokeId'] as String;
    if (_remoteStrokes.containsKey(strokeId)) {
      setState(() {
        _completedStrokes.add(_remoteStrokes[strokeId]!);
        _remoteStrokes.remove(strokeId);
      });
    }
  }

  void _onPanStart(DragStartDetails details) {
    final RenderBox? renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final localPosition = renderBox.globalToLocal(details.globalPosition);

    final paint = Paint()
      ..color = _selectedColor
      ..strokeWidth = _strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final point = DrawingPoint(
      point: localPosition,
      paint: paint,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    final strokeId = '${_myClientId}_${point.timestamp}'; // Unique ID

    setState(() {
      _currentStroke = DrawingStroke(
        id: strokeId,
        senderId: _myClientId,
        startTime: point.timestamp,
        points: [point],
      );
    });

    // Broadcast First Point
    _channel.sendBroadcastMessage(
      event: 'stroke',
      payload: {
        ...point.toJson(),
        'strokeId': strokeId,
        'senderId': _myClientId,
      },
    );
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_currentStroke == null) return;
    
    final RenderBox? renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final localPosition = renderBox.globalToLocal(details.globalPosition);

    // Reuse existing paint info for efficiency
    final paint = _currentStroke!.points.first.paint;

    final point = DrawingPoint(
      point: localPosition,
      paint: paint,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    setState(() {
      _currentStroke!.points.add(point);
    });

     // Broadcast Update
    _channel.sendBroadcastMessage(
      event: 'stroke',
      payload: {
        ...point.toJson(),
        'strokeId': _currentStroke!.id,
        'senderId': _myClientId,
      },
    );
  }

  Future<void> _onPanEnd(DragEndDetails details) async {
    if (_currentStroke == null) return;

    final completedStroke = _currentStroke!;
    
    setState(() {
      _completedStrokes.add(completedStroke);
      _currentStroke = null;
    });

    // 1. Notify listeners that stroke is done (Broadcast)
    _channel.sendBroadcastMessage(
      event: 'stroke-complete',
      payload: {
        'strokeId': completedStroke.id,
      },
    );

    // 2. Save to Database (History)
    if (widget.roomId != null) {
      try {
        await Supabase.instance.client.from('lecutre_strokes').insert({
          'lecture_id': widget.roomId,
          'stroke_id': completedStroke.id,
          'strokes_data': completedStroke.toJson(), // Use user's column name
          'created_at': DateTime.now().toIso8601String(),
        });
      } catch (e) {
        print('Error saving stroke to DB: $e');
      }
    }
  }

  void _clearBoard() {
    setState(() {
      _completedStrokes.clear();
      _remoteStrokes.clear();
      _currentStroke = null;
    });
    // Broadcast Clear
    _channel.sendBroadcastMessage(event: 'clear-board', payload: {});
    
    // OPTIONAL: Delete from DB if you want "Clear" to be permanent
  }

  void _undoAction() {
    setState(() {
      if (_completedStrokes.isNotEmpty) {
        _completedStrokes.removeLast();
      }
    });
    // Broadcast Undo
    _channel.sendBroadcastMessage(event: 'undo', payload: {});
  }

  // --- PUBLIC BROADCASTS ---
  void broadcastLectureEnd() {
    _channel.sendBroadcastMessage(event: 'lecture-ended', payload: {});
  }

  void broadcastQuiz(List<Map<String, dynamic>> quizData) {
    _channel.sendBroadcastMessage(
      event: 'start-quiz', 
      payload: {'quiz': quizData}
    );
  }

  // --- Background Logic ---

  Future<void> _pickBackground() async {
    try {
      // List files from 'uploads' folder
      final List<FileObject> objects = await Supabase.instance.client.storage.from('study materials').list(path: 'uploads');
      
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text("Select Background"),
          content: Container(
            width: double.maxFinite,
            height: 300,
            child: objects.isEmpty 
              ? const Center(child: Text("No files found."))
              : ListView.builder(
                  itemCount: objects.length,
                  itemBuilder: (context, index) {
                    final file = objects[index];
                    if (file.name == '.emptyFolderPlaceholder') return const SizedBox.shrink();
                    
                    return ListTile(
                      leading: Icon(
                        file.name.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf : Icons.image,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(file.name),
                      onTap: () {
                        Navigator.pop(context);
                        _setBackground('uploads/${file.name}'); // Add folder prefix
                      },
                    );
                  },
                ),
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error fetching files: $e")));
    }
  }

  void _setBackground(String fileName) {
    final publicUrl = Supabase.instance.client.storage.from('study materials').getPublicUrl(fileName);
    final isPdf = fileName.toLowerCase().endsWith('.pdf');

    setState(() {
      _backgroundImageUrl = publicUrl;
      _isPdf = isPdf;
      _currentPdfPage = 1;
    });

    // Save image to DB for end-of-lecture quiz (if it's an image)
    if (!isPdf && widget.roomId != null) {
      _mysqlService.addLectureImage(widget.roomId!, publicUrl).catchError((e) {
        debugPrint("Error saving lecture image: $e");
      });
    }

    _broadcastBackground(publicUrl, isPdf);
  }

  void _broadcastBackground(String url, bool isPdf) {
    // 1. Live Broadcast
    _channel.sendBroadcastMessage(
      event: 'background',
      payload: {
        'url': url,
        'type': isPdf ? 'pdf' : 'image',
      },
    );

    // 2. Save to History (Persistence)
    // We save it as a special stroke with ID 'BG_<timestamp>'
    _saveSpecialEvent('BG', {
      'url': url,
      'type': isPdf ? 'pdf' : 'image',
    });
  }

  void _changePdfPage(int page) {
    if (page < 1 || page > _totalPdfPages) return;
    _pdfViewerController.jumpToPage(page);
    // State update handled by _onPdfPageChanged callback
  }

  void _onPdfPageChanged(PdfPageChangedDetails details) {
    setState(() {
      _currentPdfPage = details.newPageNumber;
    });
    
    // Broadcast Page Change
    _channel.sendBroadcastMessage(
      event: 'page_change',
      payload: {'page': _currentPdfPage},
    );

     // Save Page Change to History
     _saveSpecialEvent('PG', {'page': _currentPdfPage});
  }

  Future<void> _saveSpecialEvent(String prefix, Map<String, dynamic> data) async {
    if (widget.roomId != null) {
      try {
        await Supabase.instance.client.from('lecutre_strokes').insert({
          'lecture_id': widget.roomId,
          'stroke_id': '${prefix}_${DateTime.now().millisecondsSinceEpoch}',
          'strokes_data': data, 
          'created_at': DateTime.now().toIso8601String(),
        });
      } catch (e) {
        print('Error saving event: $e');
      }
    }
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_channel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double screenWidth = MediaQuery.of(context).size.width;
    double screenHeight = MediaQuery.of(context).size.height;
    double keyboardHeight = MediaQuery.of(context).viewInsets.bottom;

    double cardHeight;
    if (keyboardHeight > 0) {
      cardHeight = (screenHeight - keyboardHeight) * 0.4;
    } else {
      cardHeight = screenWidth * 0.8;
    }

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 4,
      margin: const EdgeInsets.all(10),
      child: Column(
        children: [
          // Connection status bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: _isConnected ? Colors.green.shade100 : Colors.red.shade100,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            ),
            child: Row(
              children: [
                Icon(
                  _isConnected ? Icons.wifi : Icons.wifi_off,
                  size: 16,
                  color: _isConnected ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 8),
                Text(
                  _connectionStatus,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black),
                ),
              ],
            ),
          ),

          // Drawing area
          Flexible(
            child: Container(
              width: screenWidth,
              height: cardHeight,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
                child: Stack(
                  children: [
                    // 0. Background Layer
                    if (_backgroundImageUrl != null)
                      Positioned.fill(
                        child: _isPdf
                            ? SfPdfViewer.network(
                                _backgroundImageUrl!,
                                controller: _pdfViewerController,
                                onDocumentLoaded: (details) {
                                  setState(() {
                                    _totalPdfPages = details.document.pages.count;
                                  });
                                },
                                onPageChanged: _onPdfPageChanged,
                              )
                            : Image.network(
                                _backgroundImageUrl!,
                                fit: BoxFit.contain,
                                loadingBuilder: (ctx, child, loadingProgress) {
                                  if (loadingProgress == null) return child;
                                  return const Center(child: CircularProgressIndicator());
                                },
                              ),
                      ),

                    // 1. Drawing canvas (Transparent bg)
                    Container(
                      key: _canvasKey,
                      decoration: BoxDecoration(
                        color: _backgroundImageUrl == null ? Colors.white : Colors.transparent,
                      ),
                      child: GestureDetector(
                          onPanStart: _onPanStart,
                          onPanUpdate: _onPanUpdate,
                          onPanEnd: _onPanEnd,
                          child: CustomPaint(
                            painter: DrawingPainter(
                              strokes: _completedStrokes,
                              currentStroke: _currentStroke,
                              remoteStrokes: _remoteStrokes,
                            ),
                            size: Size(screenWidth, cardHeight),
                          )
                      ),
                    ),

                    // 2. Controls overlay
                    Positioned(
                      top: 16,
                      left: 16,
                      child: _buildColorPalette(),
                    ),
                    Positioned(
                      top: 16,
                      right: 16,
                      child: _buildActionButtons(),
                    ),
                    Positioned(
                      bottom: 5,
                      left: 5,
                      right: 5,
                      child: _buildStrokeWidthSlider(),
                    ),

                    // 3. PDF Controls
                    if (_isPdf)
                      Positioned(
                        bottom: 60,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 16),
                                  onPressed: () => _changePdfPage(_currentPdfPage - 1),
                                ),
                                Text(
                                  '$_currentPdfPage / $_totalPdfPages',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16),
                                  onPressed: () => _changePdfPage(_currentPdfPage + 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorPalette() {
    final colors = [Colors.black, Colors.red, Colors.blue, Colors.green, Colors.orange, Colors.purple];

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: colors.map((color) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: GestureDetector(
            onTap: () => setState(() => _selectedColor = color),
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: _selectedColor == color ? Colors.black : Colors.grey.shade400,
                  width: _selectedColor == color ? 3 : 1,
                ),
              ),
            ),
          ),
        )).toList(),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildActionButton(Icons.undo, _undoAction),
          const SizedBox(height: 8),
          _buildActionButton(Icons.clear, _clearBoard),
          const SizedBox(height: 8),
          _buildActionButton(Icons.image, _pickBackground), // Background Button
        ],
      ),
    );
  }

  Widget _buildActionButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Theme.of(context).colorScheme.inversePrimary, size: 15),
      ),
    );
  }

  Widget _buildStrokeWidthSlider() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Text('Width: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          Expanded(
            child: Slider(
              value: _strokeWidth,
              min: 1.0,
              max: 10.0,
              divisions: 9,
              onChanged: (value) => setState(() => _strokeWidth = value),
              activeColor: _selectedColor,
            ),
          ),
          Text('${_strokeWidth.round()}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
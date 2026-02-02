import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'dart:typed_data';
import 'dart:convert';

// Custom drawing data models (Same as Creator)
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

// Custom Drawing Painter for Receiver (Read-only)
class ReceiverDrawingPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final Map<String, DrawingStroke> remoteStrokes;

  ReceiverDrawingPainter({
    required this.strokes,
    required this.remoteStrokes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw completed strokes
    for (final stroke in strokes) {
      _drawStroke(canvas, stroke);
    }

    // Draw active remote strokes
    for (final remoteStroke in remoteStrokes.values) {
      _drawStroke(canvas, remoteStroke);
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

// Receiver Canvas Widget (Read-only, Supabase)
class ReceiverCanvas extends StatefulWidget {
  final String? roomId;
  final String? username;
  final String? roomPin; // Added PIN
  final String serverUrl;
  final bool animateHistory;
  final VoidCallback? onLectureEnd;
  final Function(List<Map<String, dynamic>>)? onQuizStart;

  const ReceiverCanvas({
    Key? key,
    this.roomId,
    this.username,
    this.roomPin,
    this.serverUrl = '',
    this.animateHistory = true,
    this.onLectureEnd,
    this.onQuizStart,
  }) : super(key: key);

  @override
  _ReceiverCanvasState createState() => _ReceiverCanvasState();
}

class _ReceiverCanvasState extends State<ReceiverCanvas>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // Supabase
  late RealtimeChannel _channel;
  
  // Drawing state
  List<DrawingStroke> _completedStrokes = [];
  Map<String, DrawingStroke> _remoteStrokes = {};

  // Background State
  String? _backgroundImageUrl;
  bool _isPdf = false;
  int _currentPdfPage = 1;
  final PdfViewerController _pdfViewerController = PdfViewerController();
  
  // AI Chalk State
  IO.Socket? _socket;
  Uint8List? _chalkImageBytes;
  final String _serverIp = '10.141.192.60'; // Match Faculty BoardPlusPage

  bool _isConnected = false;
  String _connectionStatus = 'Connecting...';

  @override
  void initState() {
    super.initState();
    _fetchHistory();
    _connectSupabase();
    
    // Only connect to AI server if we have a PIN (live AI session)
    if (widget.roomPin != null) {
      _connectSocket();
    }
  }

  void _connectSocket() {
    _socket = IO.io('http://$_serverIp:5000', <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': true,
    });

    _socket!.onConnect((_) {
       debugPrint('Connected to Chalk AI Server');
       if (widget.roomPin != null) {
         _socket!.emit('join_chalk_room', {'room': widget.roomPin});
         debugPrint('Joining Chalk Room: ${widget.roomPin}');
       }
    });
    
    _socket!.on('connect_error', (err) => debugPrint('Chalk AI Connect Error: $err'));
    _socket!.on('connect_timeout', (_) => debugPrint('Chalk AI Connect Timeout'));
    _socket!.on('error', (err) => debugPrint('Chalk AI Socket Error: $err'));
    
    _socket!.on('chalk_update', (data) {
      if (!mounted) return;
      if (data['image'] != null) {
        debugPrint('Received chalk_update (size: ${data['image'].length})');
        setState(() {
          _chalkImageBytes = base64Decode(data['image']);
        });
      }
    });

    _socket!.onDisconnect((_) => debugPrint('Disconnected from Chalk AI Server'));
  }

  // 1. Fetch persistent history from DB
  Future<void> _fetchHistory() async {
    final roomId = widget.roomId;
    if (roomId == null) return;

    try {
      final response = await Supabase.instance.client
          .from('lecutre_strokes')
          .select('stroke_id, strokes_data') 
          .eq('lecture_id', roomId)
          .order('created_at', ascending: true);

      final List<DrawingStroke> strokes = [];
      String? bgUrl;
      bool isPdf = false;
      int page = 1;

      for (final row in response as List) {
        final id = row['stroke_id'] as String;
        final data = row['strokes_data'] as Map<String, dynamic>;

        if (id.startsWith('BG_')) {
          bgUrl = data['url'];
          isPdf = data['type'] == 'pdf';
        } else if (id.startsWith('PG_')) {
          page = data['page'];
        } else {
          try {
             strokes.add(DrawingStroke.fromJson(data));
          } catch (e) {
            // Ignore malformed strokes
          }
        }
      }

      if (mounted) {
        // Set background first
        setState(() {
          if (bgUrl != null) {
            _backgroundImageUrl = bgUrl;
            _isPdf = isPdf;
            _currentPdfPage = page;
            if (_isPdf && page > 1) {
              Future.delayed(const Duration(milliseconds: 500), () {
                 _pdfViewerController.jumpToPage(page);
              });
            }
          }
        });

        // Now handle history: either animate it or show it instantly
        if (strokes.isNotEmpty) {
          if (!widget.animateHistory) {
            // LIVE MODE: Show everything immediately
            setState(() {
              _completedStrokes.addAll(strokes);
            });
            return;
          }

          // PLAYBACK MODE: Animate the strokes using original timing
          // Find the absolute start time of the lecture (first point of first stroke)
          int? absoluteStart;
          for (var s in strokes) {
            if (s.points.isNotEmpty) {
              absoluteStart = s.points.first.timestamp;
              break;
            }
          }

          if (absoluteStart != null) {
            final DateTime sessionStart = DateTime.now();

            for (final stroke in strokes) {
              if (!mounted) return;

              // Create a new empty stroke for remote playback
              final playbackStroke = DrawingStroke(
                id: stroke.id,
                senderId: stroke.senderId,
                startTime: stroke.startTime,
                points: [],
              );

              setState(() {
                _remoteStrokes[stroke.id] = playbackStroke;
              });

              for (final point in stroke.points) {
                if (!mounted) return;

                // Use original timing relative to the session start
                int elapsedReal = point.timestamp - absoluteStart;
                int elapsedNow = DateTime.now().difference(sessionStart).inMilliseconds;
                
                int waitTime = elapsedReal - elapsedNow;
                
                // Cap extremely long gaps (e.g. breaks) at 2 seconds for better UX
                if (waitTime > 2000) waitTime = 2000;
                
                if (waitTime > 0) {
                  await Future.delayed(Duration(milliseconds: waitTime));
                }

                if (!mounted) return;
                setState(() {
                  playbackStroke.points.add(point);
                });
              }

              // Move to completed strokes
              if (!mounted) return;
              setState(() {
                _completedStrokes.add(playbackStroke);
                _remoteStrokes.remove(stroke.id);
              });
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching history: $e');
    }
  }

  // 2. Connect to Realtime for live updates
  void _connectSupabase() {
    final roomId = widget.roomId ?? 'default_room';

    _channel = Supabase.instance.client.channel('room_$roomId');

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
          });
        })
        .onBroadcast(event: 'undo', callback: (_) {
           setState(() {
            if (_completedStrokes.isNotEmpty) {
              _completedStrokes.removeLast();
            }
          });
        })
        .onBroadcast(event: 'background', callback: (payload) {
           setState(() {
             _backgroundImageUrl = payload['url'];
             _isPdf = payload['type'] == 'pdf';
             _currentPdfPage = 1;
           });
        })
        .onBroadcast(event: 'page_change', callback: (payload) {
           final page = payload['page'] as int;
           setState(() {
             _currentPdfPage = page;
           });
           _pdfViewerController.jumpToPage(page);
        })
        .onBroadcast(event: 'lecture-ended', callback: (_) {
            if (widget.onLectureEnd != null) {
              widget.onLectureEnd!();
            }
         })
        .onBroadcast(event: 'start-quiz', callback: (payload) {
            if (widget.onQuizStart != null && payload['quiz'] != null) {
              final List<Map<String, dynamic>> quiz = List<Map<String, dynamic>>.from(payload['quiz']);
              widget.onQuizStart!(quiz);
            }
         })
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            setState(() {
              _isConnected = true;
              _connectionStatus = 'Live (Viewer)';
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
    try {
      final strokeId = data['strokeId'] as String;
      if (_remoteStrokes.containsKey(strokeId)) {
        setState(() {
          _completedStrokes.add(_remoteStrokes[strokeId]!);
          _remoteStrokes.remove(strokeId);
        });
      }
    } catch (e) {
      print('Error handling stroke complete: $e');
    }
  }


  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_channel);
    _socket?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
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
              color: _isConnected ? Colors.blue.shade100 : Colors.red.shade100,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            ),
            child: Row(
              children: [
                Icon(
                  _isConnected ? Icons.visibility : Icons.visibility_off,
                  size: 16,
                  color: _isConnected ? Colors.blue : Colors.red,
                ),
                const SizedBox(width: 8),
                Text(
                  _connectionStatus,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),

          // Drawing area (Read-only)
          Flexible(
            child: Container(
              width: screenWidth,
              height: cardHeight,
              decoration: BoxDecoration(
                color: widget.roomPin != null ? Colors.black : Colors.white, 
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
                                canShowScrollHead: false,
                                canShowScrollStatus: false,
                                enableDoubleTapZooming: false,
                                enableTextSelection: false,
                                interactionMode: PdfInteractionMode.pan,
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
                      
                    // 1. Drawing canvas
                    CustomPaint(
                      painter: ReceiverDrawingPainter(
                        strokes: _completedStrokes,
                        remoteStrokes: _remoteStrokes,
                      ),
                      size: Size(screenWidth, cardHeight),
                    ),

                    // 2. AI Chalk Layer (Physical Board Detection)
                    if (_chalkImageBytes != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: 0.9,
                            child: Image.memory(
                              _chalkImageBytes!,
                              gaplessPlayback: true, // PREVENT WHITE FLASHING
                              fit: BoxFit.fill, // Server sends warped rectangle, so fill the board area
                            ),
                          ),
                        ),
                      ),

                    // Viewer indicator overlay
                    Positioned(
                      bottom: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.8),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.visibility, color: Colors.white, size: 16),
                          ],
                        ),
                      ),
                    ),
                    
                    // Connection status overlay (when not connected)
                    if (!_isConnected)
                      Container(
                        width: screenWidth,
                        height: cardHeight,
                        color: Colors.black.withOpacity(0.3),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.hourglass_empty,
                                  size: 48,
                                  color: Colors.grey,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Connecting...',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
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
}
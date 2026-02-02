import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:image/image.dart' as img;
import 'package:video_player/video_player.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:math' as math;

class BoardPlusPage extends StatefulWidget {
  const BoardPlusPage({super.key});

  @override
  State<BoardPlusPage> createState() => _BoardPlusPageState();
}

class _BoardPlusPageState extends State<BoardPlusPage> {
  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isStreaming = false;
  bool _isInitializing = true;
  IO.Socket? _socket;
  final String _serverIp = '10.141.192.60';
  
  // High-performance state
  bool _isProcessing = false;
  DateTime? _lastFrameTime;

  // Video File State
  VideoPlayerController? _videoPlayerController;
  bool _isVideoMode = false;
  final GlobalKey _videoKey = GlobalKey();
  Timer? _videoFeedTimer;

  // ROI State (4-Point Quadrilateral)
  List<Offset> _roiPoints = [
    const Offset(0.25, 0.25), // Top-left
    const Offset(0.75, 0.25), // Top-right
    const Offset(0.75, 0.75), // Bottom-right
    const Offset(0.25, 0.75), // Bottom-left
  ];
  bool _isSelectingROI = false;

  // Session Code
  String? _currentRoomCode;

  @override
  void initState() {
    super.initState();
    
    // Generate PIN immediately when page loads
    _currentRoomCode = (100000 + math.Random().nextInt(899999)).toString();
    
    _initializeCamera();
    _initSocket();
  }

  void _initSocket() {
    // Ensure we don't create multiple sockets
    if (_socket != null) return;

    _socket = IO.io('http://$_serverIp:5000', <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': true,
      'forceNew': true,
    });

    _socket!.onConnect((_) {
      debugPrint('Connected to Streaming Server');
      // Inform server about the room immediately
      _socket!.emit('start_chalk_session', {'room': _currentRoomCode});
      debugPrint('Session started with PIN: $_currentRoomCode');
    });
    _socket!.onDisconnect((_) => debugPrint('Disconnected from Streaming Server'));
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        _controller = CameraController(
          _cameras![0],
          ResolutionPreset.high, // Upgrade to 1080p for better detail
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420,
        );
        await _controller!.initialize();
      }
    } catch (e) {
      debugPrint("Camera Init Error: $e");
    } finally {
      if (mounted) setState(() => _isInitializing = false);
    }
  }

  void _clearBoard() {
    if (_socket != null) {
      _socket!.emit('reset_chalk_session', {});
      debugPrint("Board clear request sent");
    }
  }

  @override
  void dispose() {
    _isStreaming = false;
    _videoFeedTimer?.cancel();
    _controller?.dispose();
    _videoPlayerController?.dispose();
    _socket?.dispose();
    super.dispose();
  }

  // This is the "PRO" pipeline. We use a count to allow parallel isolates
  int _framesInFlight = 0;
  final int _maxInFlight = 3; // Allow 3 frames in flight for smoother 30fps


  static Uint8List? _compressAndEnocde(CameraImage image) {
    try {
      final int width = image.width;
      final int height = image.height;
      
      // Use the image package efficiently
      final img.Image result = img.Image(width: width, height: height, numChannels: 3);

      final yBuffer = image.planes[0].bytes;
      final uBuffer = image.planes[1].bytes;
      final vBuffer = image.planes[2].bytes;

      final int yRowStride = image.planes[0].bytesPerRow;
      final int uvRowStride = image.planes[1].bytesPerRow;
      final int uvPixelStride = image.planes[1].bytesPerPixel!;

      for (int y = 0; y < height; y++) {
        final int yOffset = y * yRowStride;
        final int uvOffset = (y >> 1) * uvRowStride;
        
        for (int x = 0; x < width; x++) {
          final int yVal = yBuffer[yOffset + x];
          final int uvIdx = uvOffset + (x >> 1) * uvPixelStride;
          
          // Pre-fetch U and V
          final int uVal = uBuffer[uvIdx] - 128;
          final int vVal = vBuffer[uvIdx] - 128;

          // SUPER FAST Integer Math (shifted by 8 for precision)
          final int r = (yVal + ((vVal * 359) >> 8)).clamp(0, 255);
          final int g = (yVal - ((uVal * 88 + vVal * 183) >> 8)).clamp(0, 255);
          final int b = (yVal + ((uVal * 454) >> 8)).clamp(0, 255);

          result.setPixelRgb(x, y, r, g, b);
        }
      }

      // Higher quality for better detail in live mode
      return img.encodeJpg(result, quality: 75);
    } catch (e) {
      return null;
    }
  }


  @override
  Widget build(BuildContext context) {
    if (_isInitializing) return const Scaffold(backgroundColor: Colors.black, body: Center(child: CircularProgressIndicator()));
    
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(_isVideoMode ? "Video Processor" : "Board Plus PRO", 
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(_isSelectingROI ? Icons.check_circle : Icons.crop_free, color: _isSelectingROI ? Colors.greenAccent : Colors.white),
            onPressed: () => setState(() => _isSelectingROI = !_isSelectingROI),
          ),
          IconButton(
            icon: Icon(_isVideoMode ? Icons.camera_alt : Icons.movie_filter, color: Colors.white),
            onPressed: () {
              setState(() {
                _isVideoMode = !_isVideoMode;
                if (!_isVideoMode) {
                  _videoPlayerController?.pause();
                  _videoFeedTimer?.cancel();
                }
              });
            },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (!_isVideoMode)
            ClipRect(
              child: OverflowBox(
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: Builder(
                    builder: (context) {
                      final isPortrait = MediaQuery.of(context).orientation == Orientation.portrait;
                      final previewRatio = _controller?.value.aspectRatio ?? 1.0;
                      double w, h;
                      if (isPortrait) {
                        w = MediaQuery.of(context).size.width;
                        h = w * previewRatio;
                      } else {
                        h = MediaQuery.of(context).size.height;
                        w = h * previewRatio;
                      }
                      return SizedBox(
                        width: w,
                        height: h,
                        child: _controller != null ? CameraPreview(_controller!) : Container(),
                      );
                    },
                  ),
                ),
              ),
            )
          else
            // VIDEO FILE VIEW
            Center(
              child: _videoPlayerController != null && _videoPlayerController!.value.isInitialized
                  ? RepaintBoundary(
                      key: _videoKey,
                      child: AspectRatio(
                        aspectRatio: _videoPlayerController!.value.aspectRatio,
                        child: VideoPlayer(_videoPlayerController!),
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.video_collection, size: 80, color: Colors.white38),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: _pickAndStreamVideo,
                          icon: const Icon(Icons.file_upload),
                          label: const Text("Select Video File"),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                        ),
                      ],
                    ),
            ),
          
          // ROI SELECTOR OVERLAY (Aligned with content)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_isSelectingROI,
              child: _isVideoMode 
                ? (_videoPlayerController != null && _videoPlayerController!.value.isInitialized
                    ? Center(
                        child: AspectRatio(
                          aspectRatio: _videoPlayerController!.value.aspectRatio,
                          child: _buildROISelectorOverlay(),
                        ),
                      )
                    : Container())
                : ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: Builder(
                          builder: (context) {
                            final isPortrait = MediaQuery.of(context).orientation == Orientation.portrait;
                            final previewRatio = _controller?.value.aspectRatio ?? 1.0;
                            double w, h;
                            if (isPortrait) {
                              w = MediaQuery.of(context).size.width;
                              h = w * previewRatio;
                            } else {
                              h = MediaQuery.of(context).size.height;
                              w = h * previewRatio;
                            }
                            return SizedBox(
                              width: w,
                              height: h,
                              child: _buildROISelectorOverlay(),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
            ),
          ),
          
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 30),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withOpacity(0.8), Colors.transparent])
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!_isVideoMode)
                    GestureDetector(
                      onTap: _toggleLive,
                      child: _buildActionButton(),
                    )
                  else if (_videoPlayerController != null)
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(_videoPlayerController!.value.isPlaying ? Icons.pause_circle : Icons.play_circle, size: 60, color: Colors.white),
                          onPressed: () {
                            setState(() {
                              if (_videoPlayerController!.value.isPlaying) {
                                _videoPlayerController!.pause();
                                _videoFeedTimer?.cancel();
                              } else {
                                _videoPlayerController!.play();
                                _startVideoStreaming();
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 20),
                        IconButton(
                          icon: const Icon(Icons.folder_open, size: 40, color: Colors.white),
                          onPressed: _pickAndStreamVideo,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          
          // Clear Board Button (Top Left)
          Positioned(
            top: 50, left: 20,
            child: GestureDetector(
              onTap: _clearBoard,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.orangeAccent.withOpacity(0.9), 
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(color: Colors.black26, blurRadius: 8, offset: const Offset(0, 2)),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.refresh, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Text("CLEAR BOARD", 
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ),

          // Always show PIN badge
          if (_currentRoomCode != null)
            Positioned(
              top: 50, right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.blueAccent.withOpacity(0.9), 
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("SESSION PIN", 
                      style: GoogleFonts.outfit(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(_currentRoomCode!, 
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 4)),
                  ],
                ),
              ),
            ),
          
          // Streaming indicator (only when active)
          if (_isStreaming || (_isVideoMode && _videoPlayerController != null && _videoPlayerController!.value.isPlaying))
            Positioned(
              top: 130, right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.red.withOpacity(0.8), borderRadius: BorderRadius.circular(20)),
                child: Row(
                  children: [
                    const Icon(Icons.circle, color: Colors.white, size: 10),
                    const SizedBox(width: 8),
                    Text(_isVideoMode ? "STREAMING FILE" : "LIVE AI ACTIVE", 
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionButton() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 90, width: 90,
          decoration: BoxDecoration(
            shape: BoxShape.circle, 
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: [
              BoxShadow(color: _isStreaming ? Colors.red.withOpacity(0.5) : Colors.black26, blurRadius: 20, spreadRadius: 5)
            ]
          ),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              height: _isStreaming ? 35 : 65, width: _isStreaming ? 35 : 65,
              decoration: BoxDecoration(
                color: _isStreaming ? Colors.red : Colors.greenAccent.shade700, 
                borderRadius: BorderRadius.circular(_isStreaming ? 8 : 45)
              ),
              child: Icon(
                _isStreaming ? Icons.stop : Icons.sensors, 
                color: Colors.white, 
                size: _isStreaming ? 25 : 35
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _isStreaming ? "STOP LIVE" : "START LIVE", 
          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.2)
        ),
      ],
    );
  }

  // --- ROI SELECTOR UI ---

  Widget _buildROISelectorOverlay() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        return Stack(
          children: [
            // Quadrilateral & Lines (Custom Painter)
            IgnorePointer(
              child: CustomPaint(
                size: Size(w, h),
                painter: QuadPainter(_roiPoints, w, h, _isSelectingROI),
              ),
            ),
            
            // Draggable Handles (Only when selecting)
            if (_isSelectingROI)
              ...List.generate(4, (index) {
                return Positioned(
                  left: _roiPoints[index].dx * w - 15,
                  top: _roiPoints[index].dy * h - 15,
                  child: GestureDetector(
                    onPanUpdate: (d) {
                      setState(() {
                        double nx = (_roiPoints[index].dx + d.delta.dx / w).clamp(0.0, 1.0);
                        double ny = (_roiPoints[index].dy + d.delta.dy / h).clamp(0.0, 1.0);
                        _roiPoints[index] = Offset(nx, ny);
                      });
                    },
                    child: Container(
                      width: 35, height: 35,
                      decoration: BoxDecoration(
                        color: Colors.greenAccent.withOpacity(0.8),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                      ),
                      child: Center(
                        child: Text("${index + 1}", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                );
              }),

            // Label
            if (!_isSelectingROI)
              Positioned(
                left: _roiPoints[0].dx * w,
                top: _roiPoints[0].dy * h - 20,
                child: Text("SMART BOARD AREA", style: GoogleFonts.outfit(color: Colors.white.withOpacity(0.7), fontSize: 10, fontWeight: FontWeight.bold)),
              ),
          ],
        );
      },
    );
  }

  // --- VIDEO FILE STREAMING LOGIC ---

  Future<void> _pickAndStreamVideo() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.video);
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      
      _videoPlayerController?.dispose();
      _videoPlayerController = VideoPlayerController.file(io.File(path));
      
      await _videoPlayerController!.initialize();
      setState(() {
        _isVideoMode = true;
        // Reset ROI for new file
        _roiPoints = [
          const Offset(0.2, 0.2),
          const Offset(0.8, 0.2),
          const Offset(0.8, 0.8),
          const Offset(0.2, 0.8),
        ];
      });
      
      _clearBoard(); // Clear previous strokes for the new file
      _startVideoStreaming(); // Auto-start streaming
    }
  }

  void _startVideoStreaming() {
    _videoFeedTimer?.cancel();
    setState(() {
      _isStreaming = true;
    });

    // 30 FPS extraction from widget
    _videoFeedTimer = Timer.periodic(const Duration(milliseconds: 33), (timer) async {
      if (_videoPlayerController == null || !_videoPlayerController!.value.isPlaying) {
        timer.cancel();
        setState(() => _isStreaming = false);
        return;
      }
      _captureAndSendVideoFrame();
    });
  }

  Future<void> _captureAndSendVideoFrame() async {
    if (_isProcessing || _framesInFlight >= _maxInFlight) return;
    _isProcessing = true;
    
    try {
      if (_videoKey.currentContext == null) return;
      RenderRepaintBoundary boundary = _videoKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      
      // 1. Capture Raw Pixels (Extremely fast on UI thread)
      // Increased pixelRatio to 2.0 for high resolution
      ui.Image image = await boundary.toImage(pixelRatio: 2.0); 
      final width = image.width;
      final height = image.height;
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      
      if (byteData != null) {
        _framesInFlight++;
        final Uint8List rawBytes = byteData.buffer.asUint8List();
        
        // 2. Offload JPEG compression to background thread
        compute(_encodeRgbaToJpg, {
          'bytes': rawBytes,
          'width': width,
          'height': height,
        }).then((Uint8List? jpeg) {
          _framesInFlight--;
          if (jpeg != null && _isStreaming && _isVideoMode) {
              debugPrint("Sending Video ROI Points: $_roiPoints");
              _socket?.emit('image_frame', {
                'image': jpeg,
                'no_rotate': true,
                'roi_points': _roiPoints.map((p) => {'x': p.dx, 'y': p.dy}).toList(),
              });
          }
        });
      }
    } catch (e) {
      debugPrint("Video capture error: $e");
    } finally {
      _isProcessing = false;
    }
  }

  // Optimized RGBA to JPEG compressor for Video Files
  static Uint8List? _encodeRgbaToJpg(Map<String, dynamic> params) {
    try {
      final Uint8List bytes = params['bytes'];
      final int width = params['width'];
      final int height = params['height'];

      final img.Image image = img.Image.fromBytes(
        width: width, 
        height: height, 
        bytes: bytes.buffer,
        order: img.ChannelOrder.rgba,
      );
      
      return img.encodeJpg(image, quality: 60);
    } catch (e) {
      return null;
    }
  }

  Future<void> _toggleLive() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      if (_isStreaming) {
        // Stop Streaming
        if (_controller!.value.isStreamingImages) {
          await _controller!.stopImageStream();
        }
        
        setState(() {
          _isStreaming = false;
        });
      } else {
        // Start Live Streaming
        setState(() {
          _isStreaming = true;
        });

        // 1. Start Image Stream to Server
        try {
          await _controller!.startImageStream((CameraImage image) {
            if (!_isStreaming) return;
            if (_framesInFlight >= _maxInFlight) return;
            
            _framesInFlight++;
            compute(_compressAndEnocde, image).then((value) {
              _framesInFlight--;
              if (value != null && _isStreaming) {
                _socket?.emit('image_frame', {
                  'image': value,
                  'roi_points': _roiPoints.map((p) => {'x': p.dx, 'y': p.dy}).toList(),
                  'room_code': _currentRoomCode, // Include in payload just in case
                });
              }
            });
          });
        } catch (e) {
          debugPrint("Stream Error: $e");
        }
      }
    } catch (e) {
      debugPrint("Live Action Error: $e");
      setState(() {
        _isStreaming = false;
      });
    }
  }
}

class QuadPainter extends CustomPainter {
  final List<Offset> points;
  final double width;
  final double height;
  final bool isSelecting;

  QuadPainter(this.points, this.width, this.height, this.isSelecting);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = isSelecting ? Colors.greenAccent : Colors.white.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelecting ? 3 : 1;

    final fillPaint = Paint()
      ..color = isSelecting ? Colors.greenAccent.withOpacity(0.1) : Colors.transparent
      ..style = PaintingStyle.fill;

    final path = Path();
    path.moveTo(points[0].dx * width, points[0].dy * height);
    for (int i = 1; i < 4; i++) {
        path.lineTo(points[i].dx * width, points[i].dy * height);
    }
    path.close();

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant QuadPainter oldDelegate) => true;
}

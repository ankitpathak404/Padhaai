import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import '../components/NearbyStudent.dart'; // <-- make sure this path is correct
import 'package:nearby_connections/nearby_connections.dart' as nc;
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:open_file/open_file.dart';

class NearbyreceivePage extends StatefulWidget {
  const NearbyreceivePage({super.key});

  @override
  State<NearbyreceivePage> createState() => _NearbyreceivePageState();
}

class _NearbyreceivePageState extends State<NearbyreceivePage> {
  final TextEditingController _searchController = TextEditingController();

  // Dynamic data - starts empty, populated through discovery
  final List<Map<String, dynamic>> students = [];

  // filtered view shown in the list
  List<Map<String, dynamic>> filteredStudents = [];

  // Discovery state
  bool _isDiscovering = false;
  final Set<String> _connectedEndpoints = {};
  final Set<String> _initiatingEndpoints = {}; // Track ongoing connection requests
  
  // Track incoming file payloads
  final Map<int, Map<String, String>> _incomingFiles = {}; // payloadId -> {fileName, uri}
  String? _nextIncomingFileName; // Track the filename for the next file transfer

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => _filterStudents(_searchController.text));
    filteredStudents = List<Map<String, dynamic>>.from(students);
    _startDiscovery();
  }

  Future<bool> _checkPermissions() async {
    final permissions = [
      Permission.location,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.bluetoothAdvertise,
      Permission.nearbyWifiDevices,
    ];

    Map<Permission, PermissionStatus> statuses = await permissions.request();

    bool allGranted = statuses.values.every((status) => status.isGranted);

    if (!allGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Permissions required for Nearby Share to work"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
    return allGranted;
  }

  Future<void> _startDiscovery() async {
    if (_isDiscovering) return;

    bool hasPermissions = await _checkPermissions();
    if (!hasPermissions) return;

    // ✅ Robustness: Stop any existing discovery first
    await nc.Nearby().stopDiscovery();

    if (mounted) {
      setState(() {
        _isDiscovering = true;
      });
    }

    try {
      await nc.Nearby().startDiscovery(
        "Receiver_${DateTime.now().millisecondsSinceEpoch}",
        nc.Strategy.P2P_CLUSTER,
        serviceId: "com.example.my_nearby_service",
        onEndpointFound: (id, name, serviceId) {
          debugPrint("Found endpoint: $name ($id)");
          if (mounted) {
            setState(() {
              // Add to students list immediately with placeholder if not already there
              final existingIndex = students.indexWhere((s) => s["endpointId"] == id);
              if (existingIndex == -1) {
                students.add({
                  "name": name.isEmpty ? "Connecting..." : name,
                  "docs": <String>[],
                  "endpointId": id,
                });
                _filterStudents(_searchController.text);
              }
            });
          }
          _requestConnection(id, name);
        },
        onEndpointLost: (id) {
          debugPrint("Lost endpoint: $id");
          _connectedEndpoints.remove(id);
        },
      );
    } catch (e) {
      debugPrint("Error starting discovery: $e");
      if (mounted) {
        setState(() {
          _isDiscovering = false;
        });
      }
    }
  }

  Future<void> _stopDiscovery() async {
    try {
      await nc.Nearby().stopDiscovery();
      if (mounted) {
        setState(() {
          _isDiscovering = false;
        });
      }
    } catch (e) {
      debugPrint("Error stopping discovery: $e");
    }
  }

  void _requestConnection(String endpointId, String endpointName) {
    if (_connectedEndpoints.contains(endpointId) || _initiatingEndpoints.contains(endpointId)) return;

    _initiatingEndpoints.add(endpointId);

    nc.Nearby().requestConnection(
      "Receiver_${DateTime.now().millisecondsSinceEpoch}",
      endpointId,
      onConnectionInitiated: (endpointId, info) {
        debugPrint("Connection initiated with: ${info.endpointName}");
        
        nc.Nearby().acceptConnection(
          endpointId,
          onPayLoadRecieved: (endid, payload) {
            _handlePayload(endid, payload);
          },
          onPayloadTransferUpdate: (endid, update) {
            debugPrint("Transfer update: ${update.status} for payload ${update.id}");
            _handlePayloadTransferUpdate(endid, update);
          },
        );
      },
      onConnectionResult: (id, status) {
        debugPrint("Connection result for $id: $status");
        _initiatingEndpoints.remove(id); // Finished attempting
        if (status == nc.Status.CONNECTED) {
          _connectedEndpoints.add(id);
        }
      },
      onDisconnected: (id) {
        debugPrint("Disconnected: $id");
        _connectedEndpoints.remove(id);
        _initiatingEndpoints.remove(id);
        if (mounted) {
          setState(() {
            students.removeWhere((s) => s["endpointId"] == id);
            _filterStudents(_searchController.text);
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _stopDiscovery();
    nc.Nearby().stopAllEndpoints();
    super.dispose();
  }

  void _filterStudents(String rawQuery) {
    if (!mounted) return;
    final query = rawQuery.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        filteredStudents = List<Map<String, dynamic>>.from(students);
      } else {
        filteredStudents = students.where((student) {
          final name = (student['name']?.toString() ?? '').toLowerCase();

          // handle docs that might be List<dynamic> or even null
          final docs = (student['docs'] is Iterable)
              ? (student['docs'] as Iterable)
                  .map((d) => d?.toString().toLowerCase() ?? '')
                  .toList()
              : <String>[];

          final nameMatches = name.contains(query);
          final docMatches = docs.any((d) => d.contains(query));
          return nameMatches || docMatches;
        }).toList();
      }
    });

    debugPrint('Search "$query" -> ${filteredStudents.length} result(s)');
  }

  void _handlePayload(String endpointId, nc.Payload payload) async {
    debugPrint("========== PAYLOAD RECEIVED ==========");
    debugPrint("From endpoint: $endpointId");
    debugPrint("Payload type: ${payload.type}");
    
    if (payload.type == nc.PayloadType.BYTES) {
      if (payload.bytes == null) {
        debugPrint("❌ Payload bytes are NULL!");
        return;
      }
      
      debugPrint("Bytes length: ${payload.bytes!.length}");
      
      try {
        final text = utf8.decode(payload.bytes!);
        debugPrint("Decoded text: $text");
        
        _showSnackBar("Data packet received!");

        final decoded = jsonDecode(text);
        debugPrint("JSON decoded successfully");
        debugPrint("Decoded type: ${decoded.runtimeType}");
        
        if (decoded is Map<String, dynamic>) {
          // Check if this is file metadata
          if (decoded["type"] == "file_metadata") {
            _nextIncomingFileName = decoded["fileName"];
            debugPrint("📋 Received file metadata: $_nextIncomingFileName");
            _showSnackBar("Receiving: $_nextIncomingFileName");
            return;
          }
          
          final senderName = decoded["name"] ?? "Unknown";
          final newDocs = List<String>.from(decoded["docs"] ?? []);
          
          debugPrint("Sender name: $senderName");
          debugPrint("Docs count: ${newDocs.length}");
          debugPrint("Docs list: $newDocs");

          // Check if student already exists (matching by endpointId)
          final existingIndex =
              students.indexWhere((student) => student["endpointId"] == endpointId);
          
          debugPrint("Existing index: $existingIndex");
          debugPrint("Current students count: ${students.length}");

          if (mounted) {
            setState(() {
              if (existingIndex != -1) {
                debugPrint("Updating existing student at index $existingIndex");
                debugPrint("Old name: ${students[existingIndex]["name"]}");
                debugPrint("Old docs: ${students[existingIndex]["docs"]}");
                
                // Replace docs (don't merge, we want the latest list from sender)
                students[existingIndex]["docs"] = newDocs;
                students[existingIndex]["name"] = senderName;
                
                debugPrint("New name: ${students[existingIndex]["name"]}");
                debugPrint("New docs: ${students[existingIndex]["docs"]}");
              } else {
                debugPrint("Adding new student from payload");
                students.add({
                  "name": senderName,
                  "docs": newDocs,
                  "endpointId": endpointId,
                });
                debugPrint("Students count after add: ${students.length}");
              }
              _filterStudents(_searchController.text);
              debugPrint("Filtered students count: ${filteredStudents.length}");
            });
            _showSnackBar("✅ Updated: $senderName (${newDocs.length} files)");
            debugPrint("✅ UI UPDATE COMPLETE");
          } else {
            debugPrint("❌ Widget not mounted, skipping UI update");
          }
        } else {
          debugPrint("❌ Decoded data is not a Map");
        }
      } catch (e, stackTrace) {
        debugPrint("❌ Error processing payload: $e");
        debugPrint("Stack trace: $stackTrace");
        _showSnackBar("Error: $e");
      }
    } else if (payload.type == nc.PayloadType.FILE) {
      debugPrint("📁 FILE payload received from $endpointId");
      debugPrint("Payload ID: ${payload.id}");
      debugPrint("File URI: ${payload.uri}");
      
      // Store the payload ID and URI for tracking
      // We'll handle the actual file in onPayloadTransferUpdate when it completes
      if (payload.id != null && payload.uri != null) {
        // Use the filename from metadata if available, otherwise use a default
        String fileName = _nextIncomingFileName ?? "received_file_${DateTime.now().millisecondsSinceEpoch}";
        
        _incomingFiles[payload.id!] = {
          'fileName': fileName,
          'uri': payload.uri!,
        };
        debugPrint("Tracking file transfer: $fileName (ID: ${payload.id})");
        debugPrint("Content URI: ${payload.uri}");
        
        // Clear the stored filename for the next transfer
        _nextIncomingFileName = null;
      }
    }
  }
  
  void _handlePayloadTransferUpdate(String endpointId, nc.PayloadTransferUpdate update) async {
    if (update.status == nc.PayloadStatus.SUCCESS && _incomingFiles.containsKey(update.id)) {
      debugPrint("✅ File transfer completed for payload ${update.id}");
      
      final fileInfo = _incomingFiles[update.id]!;
      final fileName = fileInfo['fileName']!;
      final contentUri = fileInfo['uri']!;
      
      try {
        // Get the Downloads directory
        final downloadsDir = Directory('/storage/emulated/0/Download/');
        if (!await downloadsDir.exists()) {
          await downloadsDir.create(recursive: true);
        }
        
        // Use Nearby's built-in method to copy the file from content URI
        final destPath = '${downloadsDir.path}/$fileName';
        
        try {
          // Use the Nearby library's convenience method to copy file
          await nc.Nearby().copyFileAndDeleteOriginal(contentUri, destPath);
          
          debugPrint("✅ File saved to: $destPath");
          _showSnackBar("Saved to: ${downloadsDir.path}");
          
          if (mounted) {
            _showOpenFileDialog(destPath, fileName, downloadsDir.path);
          }
        } catch (e) {
          debugPrint("❌ Error copying file: $e");
          _showSnackBar("Error saving file: $e");
        }
        
        // Clean up
        _incomingFiles.remove(update.id);
      } catch (e) {
        debugPrint("❌ Error handling completed file: $e");
        _showSnackBar("Error saving file: $e");
      }
    }
  }

  void _requestFile(String endpointId, String fileName) async {
    final payload = {
      "type": "request_file",
      "fileName": fileName,
    };
    final bytes = utf8.encode(jsonEncode(payload));
    try {
      await nc.Nearby().sendBytesPayload(endpointId, bytes);
      _showSnackBar("Requesting $fileName...");
    } catch (e) {
      debugPrint("Error requesting file: $e");
      _showSnackBar("Failed to request $fileName");
    }
  }

  void _showSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showOpenFileDialog(String filePath, String fileName, String directory) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("File Downloaded"),
        content: Text("$fileName\n\nSaved to:\n$directory\n\nWould you like to open it now?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Later"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              final result = await OpenFile.open(filePath);
              if (result.type != ResultType.done) {
                if (mounted) {
                  _showSnackBar("Couldn't open file: ${result.message}");
                }
              }
            },
            child: const Text("Open Now"),
          ),
        ],
      ),
    );
  }

  void _refreshDiscovery() {
    _stopDiscovery().then((_) {
      Future.delayed(const Duration(milliseconds: 500), () {
        _startDiscovery();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primary,
      appBar: AppBar(
        title: Text(
          "📥 Manual Receiver",
          style: GoogleFonts.roboto(
            color: Theme.of(context).colorScheme.inversePrimary,
            fontWeight: FontWeight.w900,
            fontSize: 25,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _isDiscovering ? Icons.stop : Icons.refresh,
              color: Theme.of(context).colorScheme.inversePrimary,
            ),
            onPressed: _isDiscovering ? _stopDiscovery : _refreshDiscovery,
            tooltip: _isDiscovering ? 'Stop Discovery' : 'Refresh Discovery',
          ),
        ],
      ),
      body: Column(
        children: [
          // Discovery status indicator
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: _isDiscovering
                ? Colors.green.withOpacity(0.1)
                : Colors.orange.withOpacity(0.1),
            child: Row(
              children: [
                Icon(
                  _isDiscovering ? Icons.radar : Icons.radar_outlined,
                  color: _isDiscovering ? Colors.green : Colors.orange,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  _isDiscovering
                      ? 'Discovering nearby devices... (${students.length} found)'
                      : 'Discovery stopped (${students.length} devices found)',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.inversePrimary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          // Search bar
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: "Search student or document...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? IconButton(
                  icon: const Icon(Icons.radar),
                  onPressed: _refreshDiscovery,
                  tooltip: 'Refresh Discovery',
                )
                    : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _filterStudents('');
                      },
                    ),
                    IconButton(
                      color: Theme.of(context).colorScheme.inversePrimary,
                      icon: const Icon(Icons.radar),
                      onPressed: _refreshDiscovery,
                      tooltip: 'Refresh Discovery',
                    ),
                  ],
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: _filterStudents,
            ),
          ),

          // List of students
          Expanded(
            child: filteredStudents.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _isDiscovering ? Icons.radar : Icons.devices,
                    size: 64,
                    color: Theme.of(context).colorScheme.inversePrimary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isDiscovering
                        ? 'Searching for nearby devices...'
                        : students.isEmpty
                        ? 'No devices found\nTap the radar button to search'
                        : 'No students or docs match your search',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.inversePrimary,
                      fontSize: 16,
                    ),
                  ),
                  if (!_isDiscovering && students.isEmpty) ...[
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _startDiscovery,
                      icon: const Icon(Icons.radar),
                      label: const Text('Start Discovery'),
                    ),
                  ],
                ],
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: filteredStudents.length,
              itemBuilder: (context, index) {
                final student = filteredStudents[index];
                return StudentTile(
                  key: ValueKey(student["endpointId"]),
                  studentName: student["name"],
                  docList: List<String>.from(student["docs"] ?? []),
                  onDocTap: (docName) {
                    final eId = student["endpointId"];
                    if (eId != null) {
                      _requestFile(eId, docName);
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
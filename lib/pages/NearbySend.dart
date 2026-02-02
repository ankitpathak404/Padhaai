import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:nearby_connections/nearby_connections.dart' as nc;

class NearbysendPage extends StatefulWidget {
  const NearbysendPage({super.key});

  @override
  State<NearbysendPage> createState() => _NearbysendPageState();
}

class _NearbysendPageState extends State<NearbysendPage> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();

  // Dynamic data - discovered nearby receivers
  final List<Map<String, dynamic>> nearbyReceivers = [];

  // filtered view shown in the list
  List<Map<String, dynamic>> filteredReceivers = [];

  // Store selected files and user info
  final List<String> selectedFiles = [];
  String userName = "";

  // Advertising state
  bool _isAdvertising = false;
  final Set<String> _connectedEndpoints = {};

  @override
  void initState() {
    super.initState();
    filteredReceivers = List<Map<String, dynamic>>.from(nearbyReceivers);
    _searchController.addListener(() => _filterReceivers(_searchController.text));
    _showNameDialog();
  }

  void _showNameDialog() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Enter Your Name'),
          content: TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              hintText: 'Your name',
              border: OutlineInputBorder(),
            ),
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveName(),
          ),
          actions: [
            TextButton(
              onPressed: _saveName,
              child:  Text('Continue',style: TextStyle(color: Theme.of(context).colorScheme.inversePrimary),),
            ),
          ],
        ),
      );
    });
  }

  void _saveName() {
    if (_nameController.text.trim().isNotEmpty) {
      setState(() {
        userName = _nameController.text.trim();
      });
      Navigator.of(context).pop();
      _startAdvertising();
    }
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

  Future<void> _startAdvertising() async {
    if (_isAdvertising || userName.isEmpty) return;

    bool hasPermissions = await _checkPermissions();
    if (!hasPermissions) {
      if (mounted) {
        setState(() {
          _isAdvertising = false;
        });
      }
      return;
    }

    // ✅ Robustness: Stop any existing advertising first
    await nc.Nearby().stopAdvertising();

    if (mounted) {
      setState(() {
        _isAdvertising = true;
      });
    }

    try {
      await nc.Nearby().startAdvertising(
        userName,                     // 1st positional: endpointName
        nc.Strategy.P2P_CLUSTER,      // 2nd positional: Strategy
        serviceId: "com.example.my_nearby_service",   // ✅ must be named
        onConnectionInitiated: (endpointId, info) {
          debugPrint("Connection initiated with: ${info.endpointName}");

          nc.Nearby().acceptConnection(
            endpointId,
            onPayLoadRecieved: (endid, payload) {
              debugPrint("Received payload from $endid, type: ${payload.type}");
              if (payload.type == nc.PayloadType.BYTES) {
                String data = utf8.decode(payload.bytes!);
                debugPrint("Data received: $data");
                try {
                  final decoded = jsonDecode(data);
                  if (decoded is Map<String, dynamic> && decoded['type'] == 'request_file') {
                    _handleFileRequest(endid, decoded['fileName']);
                  }
                } catch (e) {
                  debugPrint("Error parsing request: $e");
                }
              }
            },
            onPayloadTransferUpdate: (endid, update) {
              debugPrint("Transfer update from $endid: ${update.status}");
            },
          );
        },
        onConnectionResult: (endpointId, status) {
          debugPrint("Connection result for $endpointId: $status");
          if (status == nc.Status.CONNECTED) {
            _connectedEndpoints.add(endpointId);
            _addDiscoveredReceiver(
                endpointId,
                "Receiver_${endpointId.length > 6 ? endpointId.substring(0, 6) : endpointId}");

            // ✅ AUTO-SYNC: Send my info after a short delay to ensure channel stability
            debugPrint("Triggering auto-sync for $endpointId in 1s...");
            Future.delayed(const Duration(seconds: 1), () {
              _sendToReceiver(endpointId, "Receiver");
            });
          }
        },
        onDisconnected: (endpointId) {
          debugPrint("Disconnected: $endpointId");
          _connectedEndpoints.remove(endpointId);
          _removeDiscoveredReceiver(endpointId);
        },
      );


    } catch (e) {
      debugPrint("Error starting advertising: $e");
      if (mounted) {
        setState(() {
          _isAdvertising = false;
        });
      }
    }
  }


  Future<void> _stopAdvertising() async {
    if (!_isAdvertising) return;
    try {
      await nc.Nearby().stopAdvertising();
      if (mounted) {
        setState(() {
          _isAdvertising = false;
        });
      }
      debugPrint("Stopped advertising");
    } catch (e) {
      debugPrint("Error stopping advertising: $e");
    }
  }



  void _addDiscoveredReceiver(String endpointId, String receiverName) {
    if (mounted) {
      setState(() {
        // Check if receiver already exists
        final existingIndex = nearbyReceivers.indexWhere(
            (receiver) => receiver["endpointId"] == endpointId);

        if (existingIndex == -1) {
          nearbyReceivers.add({
            "name": receiverName,
            "endpointId": endpointId,
            "status": "Connected",
            "docs": selectedFiles.map((path) => path.split('/').last).toList(),
          });
          _filterReceivers(_searchController.text);
        }
      });
    }
  }

  void _removeDiscoveredReceiver(String endpointId) {
    if (mounted) {
      setState(() {
        nearbyReceivers
            .removeWhere((receiver) => receiver["endpointId"] == endpointId);
        _filterReceivers(_searchController.text);
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _stopAdvertising();
    nc.Nearby().stopAllEndpoints();
    super.dispose();
  }

  void _filterReceivers(String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        filteredReceivers = List<Map<String, dynamic>>.from(nearbyReceivers);
      } else {
        filteredReceivers = nearbyReceivers.where((receiver) {
          final name = (receiver['name']?.toString() ?? '').toLowerCase();
          final status = (receiver['status']?.toString() ?? '').toLowerCase();

          final nameMatches = name.contains(query);
          final statusMatches = status.contains(query);
          return nameMatches || statusMatches;
        }).toList();
      }
    });

    debugPrint('Search "$query" -> ${filteredReceivers.length} result(s)');
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
    );

    if (result != null) {
      setState(() {
        selectedFiles.clear();
        selectedFiles.addAll(
            result.files
                .where((file) => file.path != null)
                .map((file) => file.path!)
        );
      });

      // Update docs for existing receivers and broadcast to them
      for (var receiver in nearbyReceivers) {
        receiver["docs"] =
            selectedFiles.map((path) => path.split('/').last).toList();
        _sendToReceiver(receiver["endpointId"], receiver["name"]);
      }

      debugPrint("Files selected and broadcast to ${nearbyReceivers.length} receivers.");
    }
  }

  Future<void> _sendToReceiver(String endpointId, String receiverName) async {
    // Note: We proceed even if selectedFiles is empty so the receiver 
    // at least gets our Name and sees an explicit "No files" state.

    debugPrint("========== SENDING DATA ==========");
    debugPrint("To endpoint: $endpointId");
    debugPrint("Sender name: $userName");
    debugPrint("Selected files count: ${selectedFiles.length}");
    debugPrint("Files: $selectedFiles");

    try {
      // Create payload with user info and file list
      final payload = {
        "name": userName,
        "docs": selectedFiles.map((path) => path.split('/').last).toList(),
        "timestamp": DateTime.now().toIso8601String(),
      };

      final jsonString = jsonEncode(payload);
      debugPrint("JSON Payload: $jsonString");
      debugPrint("Payload size: ${jsonString.length} chars");
      
      final bytes = utf8.encode(jsonString);
      debugPrint("Bytes size: ${bytes.length}");

      await nc.Nearby().sendBytesPayload(endpointId, bytes);
      debugPrint("✅ Payload sent successfully!");

      _showSnackBar("Sent ${selectedFiles.length} files to $receiverName");

    } catch (e) {
      debugPrint("❌ Error sending to $endpointId: $e");
      _showSnackBar("Failed to send to $receiverName");
    }
  }

  void _handleFileRequest(String endpointId, String fileName) async {
    // Find the file path from selectedFiles
    final filePath = selectedFiles.firstWhere(
      (path) => path.split('/').last == fileName,
      orElse: () => "",
    );

    if (filePath.isNotEmpty) {
      debugPrint("Sending file $fileName to $endpointId");
      try {
        // First, send filename metadata
        final metadata = {
          "type": "file_metadata",
          "fileName": fileName,
        };
        final metadataBytes = utf8.encode(jsonEncode(metadata));
        await nc.Nearby().sendBytesPayload(endpointId, metadataBytes);
        debugPrint("📋 Sent filename metadata: $fileName");
        
        // Small delay to ensure metadata arrives first
        await Future.delayed(const Duration(milliseconds: 100));
        
        // Then send the actual file
        await nc.Nearby().sendFilePayload(endpointId, filePath);
        debugPrint("📁 Sent file payload: $filePath");
      } catch (e) {
        debugPrint("Error sending file: $e");
      }
    } else {
      debugPrint("File $fileName not found in selectedFiles");
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _restartAdvertising() {
    _stopAdvertising().then((_) {
      Future.delayed(const Duration(milliseconds: 500), () {
        _startAdvertising();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primary,
      appBar: AppBar(
        title: Text(
          "📤 Manual Sender${userName.isNotEmpty ? ' - $userName' : ''}",
          style: GoogleFonts.roboto(
            color: Theme.of(context).colorScheme.inversePrimary,
            fontWeight: FontWeight.w900,
            fontSize: 20,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _isAdvertising ? Icons.stop : Icons.wifi_tethering,
              color: Theme.of(context).colorScheme.inversePrimary,
            ),
            onPressed: _isAdvertising ? _stopAdvertising : _restartAdvertising,
            tooltip: _isAdvertising ? 'Stop Advertising' : 'Start Advertising',
          ),
        ],
      ),
      body: Column(
        children: [
          // Advertising status indicator
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: _isAdvertising
                ? Colors.green.withOpacity(0.1)
                : Colors.red.withOpacity(0.1),
            child: Row(
              children: [
                Icon(
                  _isAdvertising ? Icons.wifi_tethering : Icons.wifi_tethering_off,
                  color: _isAdvertising ? Colors.green : Colors.red,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  _isAdvertising
                      ? 'Advertising as "$userName" (${nearbyReceivers.length} receivers found)'
                      : 'Not advertising - tap the wifi icon to start',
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
                hintText: "Search receivers...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? IconButton(
                  icon: const Icon(Icons.wifi_tethering),
                  onPressed: _restartAdvertising,
                  tooltip: 'Restart Advertising',
                )
                    : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _filterReceivers('');
                      },
                    ),
                    IconButton(
                      color: Theme.of(context).colorScheme.inversePrimary,
                      icon: const Icon(Icons.wifi_tethering),
                      onPressed: _restartAdvertising,
                      tooltip: 'Restart Advertising',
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
              onSubmitted: _filterReceivers,
            ),
          ),

          // File picker widget
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              ],
            ),
            child: Column(
              children: [
                ElevatedButton.icon(
                  onPressed: _pickFiles,
                  icon:  Icon(Icons.attach_file,color:Theme.of(context).colorScheme.inversePrimary,),
                  label: Text(
                    selectedFiles.isEmpty ? "Select Files to Send" : "Change Files (${selectedFiles.length})",
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w500,
                      color:Theme.of(context).colorScheme.inversePrimary,
                      fontSize: 16,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(45),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (selectedFiles.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Selected files (${selectedFiles.length}):",
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...selectedFiles.take(3).map((path) => Text(
                          "• ${path.split('/').last}",
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 11,
                          ),
                          overflow: TextOverflow.ellipsis,
                        )),
                        if (selectedFiles.length > 3)
                          Text(
                            "• ... and ${selectedFiles.length - 3} more",
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // List of nearby receivers
          Expanded(
            child: filteredReceivers.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _isAdvertising ? Icons.wifi_tethering : Icons.wifi_tethering_off,
                    size: 64,
                    color: Theme.of(context).colorScheme.inversePrimary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isAdvertising
                        ? 'Waiting for receivers to connect...'
                        : nearbyReceivers.isEmpty
                        ? 'Start advertising to find receivers'
                        : 'No receivers match your search',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.inversePrimary,
                      fontSize: 16,
                    ),
                  ),
                  if (!_isAdvertising) ...[
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _startAdvertising,
                      icon: const Icon(Icons.wifi_tethering),
                      label: const Text('Start Advertising'),
                    ),
                  ],
                ],
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: filteredReceivers.length,
              itemBuilder: (context, index) {
                final receiver = filteredReceivers[index];
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.green,
                      child: const Icon(Icons.person, color: Colors.white),
                    ),
                    title: Text(receiver["name"] ?? "Unknown Receiver"),
                    subtitle: Text("Status: ${receiver["status"]}"),
                    trailing: ElevatedButton(
                      onPressed: selectedFiles.isEmpty
                          ? null
                          : () => _sendToReceiver(
                          receiver["endpointId"],
                          receiver["name"]
                      ),
                      child: const Text("Send"),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
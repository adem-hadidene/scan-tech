import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'camera_screen.dart';
import 'history.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Detect Your Object',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,           // white button background
            foregroundColor: Colors.blue[900],       // dark blue text color
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: Colors.blue[900],       // dark blue for text buttons too
          ),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  File? _imageFile;
  final ImagePicker _picker = ImagePicker();
  bool _loading = false;
  bool _serverError = false;
  bool _showConfirmButton = false;

  List<dynamic> _detections = [];
  final String apiUrl = 'http://192.168.1.12:5000/predict';

  Future<void> _pickImage() async {
    final XFile? pickedFile = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedFile == null) return;

    setState(() {
      _imageFile = File(pickedFile.path);
      _detections = [];
      _serverError = false;
      _showConfirmButton = true;
    });
  }

  Future<void> _sendImage() async {
    if (_imageFile == null) return;

    setState(() {
      _loading = true;
      _detections = [];
      _serverError = false;
      _showConfirmButton = false;
    });

    try {
      print('Sending image to server...');
      final bytes = await _imageFile!.readAsBytes();
      final base64Image = base64Encode(bytes);

      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'image': base64Image}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        print('Response received successfully');
        final jsonResponse = jsonDecode(response.body);

        setState(() {
          _detections = jsonResponse['detections'] ?? [];
          _serverError = false;
        });
        _saveToHistory(_imageFile!.path, _detections);
      } else {
        print('Server responded with error: ${response.statusCode}');
        setState(() {
          _serverError = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server Error: ${response.statusCode}')),
        );
      }
    } catch (e) {
      print('Error sending image: $e');
      setState(() {
        _serverError = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to connect to server: $e')),
      );
    }

    setState(() {
      _loading = false;
    });
  }

  Future<void> _saveToHistory(String imagePath, List detections) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> history = prefs.getStringList('history') ?? [];
    final entry = jsonEncode({
      'imagePath': imagePath,
      'detections': detections,
      'timestamp': DateTime.now().toIso8601String(),
    });
    history.add(entry);
    await prefs.setStringList('history', history);
  }

  Future<void> _openCameraAndGetResult() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CameraScreen()),
    );

    if (result != null && result is Map) {
      setState(() {
        _imageFile = File(result['imagePath']);
        _detections = result['detections'];
        _serverError = false;
        _showConfirmButton = false;
      });
      _saveToHistory(result['imagePath'], _detections);
    }
  }

  Widget _buildDetectionsList() {
    if (_serverError) return const SizedBox.shrink();
    if (_detections.isEmpty) return const Text('No detections yet.');
    return ListView.builder(
      shrinkWrap: true,
      itemCount: _detections.length,
      itemBuilder: (context, index) {
        final det = _detections[index];
        return ListTile(
          title: Text(det['label']),
          subtitle: Text(
            'Confidence: ${(det['confidence'] * 100).toStringAsFixed(2)}%\n${det['definition']}',
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detect Your Object'),
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistoryScreen()),
              );
            },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/images/home-scrren.jpg', fit: BoxFit.cover),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _imageFile != null
                    ? Stack(
                  alignment: Alignment.topRight,
                  children: [
                    Image.file(_imageFile!, height: 250),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.red,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, size: 18, color: Colors.white),
                          onPressed: () {
                            setState(() {
                              _imageFile = null;
                              _detections = [];
                              _serverError = false;
                              _showConfirmButton = false;
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                )
                    : Container(
                  height: 250,
                  color: Colors.transparent,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _pickImage,
                  child: const Text('Pick Image from Gallery'),
                ),
                ElevatedButton(
                  onPressed: _openCameraAndGetResult,
                  child: const Text('Capture Image with Camera'),
                ),
                const SizedBox(height: 10),
                if (_showConfirmButton)
                  ElevatedButton(
                    onPressed: _loading ? null : _sendImage,
                    child: _loading
                        ? const CircularProgressIndicator(color: Colors.blue)
                        : const Text('Confirm and Send to Server'),
                  ),
                const SizedBox(height: 20),
                Expanded(child: _buildDetectionsList()),
              ],
            ),
          ),
          if (_loading)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
    );
  }
}

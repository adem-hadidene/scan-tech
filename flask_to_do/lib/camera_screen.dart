  import 'package:camera/camera.dart';
  import 'package:flutter/material.dart';
  import 'dart:io';
  import 'package:http/http.dart' as http;
  import 'dart:convert';

  class CameraScreen extends StatefulWidget {
    const CameraScreen({super.key});

    @override
    _CameraScreenState createState() => _CameraScreenState();
  }

  class _CameraScreenState extends State<CameraScreen> {
    CameraController? _controller;
    bool _isCameraInitialized = false;
    bool _isTakingPicture = false;
    File? _capturedImage;
    bool _showPreview = false;

    bool _isFlashOn = false; // Track flash state
    bool _sending = false; // Track sending state

    final String apiUrl = 'http://192.168.1.12:5000/predict';

    @override
    void initState() {
      super.initState();
      _initializeCamera();
    }

    Future<void> _initializeCamera() async {
      final cameras = await availableCameras();
      _controller = CameraController(cameras.first, ResolutionPreset.medium);
      await _controller!.initialize();
      await _controller!.setFlashMode(FlashMode.off); // start with flash off
      setState(() {
        _isCameraInitialized = true;
        _isFlashOn = false;
      });
    }

    Future<void> _toggleFlash() async {
      if (!_isCameraInitialized) return;

      try {
        if (_isFlashOn) {
          await _controller!.setFlashMode(FlashMode.off);
        } else {
          await _controller!.setFlashMode(FlashMode.torch);
        }
        setState(() {
          _isFlashOn = !_isFlashOn;
        });
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error toggling flash: $e')),
        );
      }
    }

    Future<void> _takePicture() async {
      if (!_isCameraInitialized || _isTakingPicture) return;
      setState(() => _isTakingPicture = true);

      final XFile file = await _controller!.takePicture();
      _capturedImage = File(file.path);

      setState(() {
        _isTakingPicture = false;
        _showPreview = true;
      });
    }

    Future<void> _confirmAndSend() async {
      if (_capturedImage == null) return;

      setState(() {
        _sending = true;
      });

      try {
        final imageBytes = await _capturedImage!.readAsBytes();
        final base64Image = base64Encode(imageBytes);

        final response = await http.post(
          Uri.parse(apiUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'image': base64Image}),
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final jsonResponse = jsonDecode(response.body);
          Navigator.pop(context, {
            'imagePath': _capturedImage!.path,
            'detections': jsonResponse['detections'],
          });
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Server error: ${response.statusCode}')),
          );
        }
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to connect to server: $e')),
        );
      }

      setState(() {
        _sending = false;
      });
    }

    @override
    Widget build(BuildContext context) {
      return Scaffold(
        appBar: AppBar(title: const Text('Camera Detection')),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Background image aligned to the right part
            Image.asset(
              'assets/images/camera-screen.jpg',
              fit: BoxFit.cover,
            ),
            _isCameraInitialized
                ? _showPreview
                ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.file(_capturedImage!, height: 400),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red),
                      onPressed: () {
                        setState(() => _showPreview = false);
                      },
                      child: const Text("Retake"),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green),
                      onPressed: _sending ? null : _confirmAndSend,
                      child: _sending
                          ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                          : const Text("Confirm"),
                    ),
                  ],
                ),
              ],
            )
                : Column(
              children: [
                AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: CameraPreview(_controller!),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: _isTakingPicture ? null : _takePicture,
                      child: const Text("Capture"),
                    ),
                    const SizedBox(width: 20),
                    ElevatedButton(
                      onPressed: _toggleFlash,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isFlashOn
                            ? Colors.yellow[700]
                            : Colors.grey,
                      ),
                      child: Icon(
                        _isFlashOn ? Icons.flash_on : Icons.flash_off,
                        color: _isFlashOn ? Colors.black : Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            )
                : const Center(child: CircularProgressIndicator()),
          ],
        ),
      );
    }

    @override
    void dispose() {
      _controller?.dispose();
      super.dispose();
    }
  }

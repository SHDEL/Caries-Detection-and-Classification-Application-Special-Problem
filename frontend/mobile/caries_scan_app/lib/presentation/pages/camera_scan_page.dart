import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/outline_app_button.dart';
import 'package:caries_scan_app/presentation/widgets/primary_app_button.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// ข้อมูลแต่ละมุมของการถ่ายภาพช่องปาก (3 มุม)
class ScanAngleInfo {
  final int index;
  final String shortTitle;
  final String fullTitle;
  final String instruction;
  final IconData icon;

  const ScanAngleInfo({
    required this.index,
    required this.shortTitle,
    required this.fullTitle,
    required this.instruction,
    required this.icon,
  });
}

/// ข้อมูลรูปที่ถ่ายแล้วในแต่ละมุม
class CapturedAnglePhoto {
  final XFile file;
  final Uint8List bytes;

  const CapturedAnglePhoto({
    required this.file,
    required this.bytes,
  });
}

/// [CameraScanPage] หน้ากล้องถ่ายภาพช่องปาก 3 มุม พร้อมพรีวิวก่อนส่งวิเคราะห์ด้วย AI
class CameraScanPage extends StatefulWidget {
  final void Function(List<XFile> capturedFiles)? onScanSubmitted;

  const CameraScanPage({
    this.onScanSubmitted,
    super.key,
  });

  @override
  State<CameraScanPage> createState() => _CameraScanPageState();
}

class _CameraScanPageState extends State<CameraScanPage>
    with WidgetsBindingObserver {
  static const List<ScanAngleInfo> _angles = [
    ScanAngleInfo(
      index: 0,
      shortTitle: 'ด้านหน้า',
      fullTitle: 'มุมที่ 1: ฟันด้านหน้า (Front View)',
      instruction: 'กัดฟันเบา ๆ และยิ้มกว้างให้เห็นฟันหน้าทั้งบนและล่างชัดเจน',
      icon: Icons.sentiment_satisfied_alt_rounded,
    ),
    ScanAngleInfo(
      index: 1,
      shortTitle: 'ฟันบน',
      fullTitle: 'มุมที่ 2: ฟันด้านบน (Upper Arch)',
      instruction: 'อ้าปากกว้างและเงยหน้าเล็กน้อย ให้เห็นด้านบดเคี้ยวของฟันบน',
      icon: Icons.keyboard_arrow_up_rounded,
    ),
    ScanAngleInfo(
      index: 2,
      shortTitle: 'ฟันล่าง',
      fullTitle: 'มุมที่ 3: ฟันด้านล่าง (Lower Arch)',
      instruction: 'อ้าปากกว้างและก้มหน้าเล็กน้อย ให้เห็นด้านบดเคี้ยวของฟันล่าง',
      icon: Icons.keyboard_arrow_down_rounded,
    ),
  ];

  final ImagePicker _imagePicker = ImagePicker();

  List<CameraDescription> _cameras = [];
  CameraController? _cameraController;
  int _selectedCameraIdx = 0;
  bool _isCameraInitialized = false;
  bool _isInitializingCamera = true;
  String? _cameraError;
  FlashMode _flashMode = FlashMode.off;

  int _currentAngleIndex = 0;
  final Map<int, CapturedAnglePhoto> _capturedPhotos = {};
  bool _isCapturing = false;
  bool _isReviewMode = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCameras();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final CameraController? controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive) {
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _setupCameraController(_cameras[_selectedCameraIdx]);
    }
  }

  Future<void> _initCameras() async {
    setState(() {
      _isInitializingCamera = true;
      _cameraError = null;
    });

    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isInitializingCamera = false;
          _isCameraInitialized = false;
          _cameraError = 'ไม่พบอุปกรณ์กล้อง สามารถเลือกรูปถ่ายจากคลังภาพแทนได้';
        });
        return;
      }

      await _setupCameraController(_cameras[_selectedCameraIdx]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _isCameraInitialized = false;
        _cameraError = 'ไม่สามารถเปิดใช้งานกล้องได้ กรุณาอนุญาตสิทธิ์การใช้กล้อง หรือเลือกจากคลังภาพ';
      });
    }
  }

  Future<void> _setupCameraController(CameraDescription description) async {
    final previousController = _cameraController;
    if (previousController != null) {
      await previousController.dispose();
    }

    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    _cameraController = controller;

    try {
      await controller.initialize();
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        // บางอุปกรณ์หรือกล้องหน้าไม่รองรับ FlashMode
      }
      if (!mounted) return;
      setState(() {
        _isCameraInitialized = true;
        _isInitializingCamera = false;
        _cameraError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCameraInitialized = false;
        _isInitializingCamera = false;
        _cameraError = 'ไม่สามารถเริ่มต้นกล้องได้ สามารถเลือกรูปจากคลังภาพแทนได้';
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    setState(() {
      _isCameraInitialized = false;
      _isInitializingCamera = true;
      _selectedCameraIdx = (_selectedCameraIdx + 1) % _cameras.length;
    });
    await _setupCameraController(_cameras[_selectedCameraIdx]);
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    final FlashMode nextMode = _flashMode == FlashMode.off
        ? FlashMode.torch
        : (_flashMode == FlashMode.torch ? FlashMode.auto : FlashMode.off);

    try {
      await controller.setFlashMode(nextMode);
      setState(() {
        _flashMode = nextMode;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กล้องตัวนี้ไม่รองรับการเปิดแฟลช'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _takePicture() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
    });

    try {
      final XFile file = await controller.takePicture();
      final Uint8List bytes = await file.readAsBytes();
      _savePhotoForCurrentAngle(CapturedAnglePhoto(file: file, bytes: bytes));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เกิดข้อผิดพลาดในการถ่ายภาพ: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCapturing = false;
        });
      }
    }
  }

  Future<void> _pickFromGallery({int? targetAngleIndex}) async {
    if (_isCapturing) return;

    final int angleIdx = targetAngleIndex ?? _currentAngleIndex;

    try {
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (pickedFile == null) return;

      final Uint8List bytes = await pickedFile.readAsBytes();
      if (!mounted) return;

      setState(() {
        _currentAngleIndex = angleIdx;
      });
      _savePhotoForCurrentAngle(
        CapturedAnglePhoto(file: pickedFile, bytes: bytes),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถเลือกรูปภาพได้: $e')),
      );
    }
  }

  void _savePhotoForCurrentAngle(CapturedAnglePhoto photo) {
    setState(() {
      _capturedPhotos[_currentAngleIndex] = photo;

      // หากยังถ่ายไม่ครบ 3 มุม ให้เลื่อนไปยังมุมถัดไปที่ยังว่างอยู่โดยอัตโนมัติ
      if (_capturedPhotos.length < _angles.length) {
        for (int i = 0; i < _angles.length; i++) {
          if (!_capturedPhotos.containsKey(i)) {
            _currentAngleIndex = i;
            break;
          }
        }
      } else {
        // ถ่ายครบทั้ง 3 มุมแล้ว เปิดหน้าพรีวิวตรวจสอบรูปภาพ
        _isReviewMode = true;
      }
    });
  }

  Future<void> _submitScan() async {
    if (_capturedPhotos.length < _angles.length || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      // ปิดไฟแฟลชก่อนออกจากหน้ากล้อง
      try {
        await _cameraController?.setFlashMode(FlashMode.off);
      } catch (_) {}

      final files = List<XFile>.generate(
        _angles.length,
        (index) => _capturedPhotos[index]!.file,
      );

      // จำลองเวลาส่งประมวลผล AI สั้น ๆ เพื่อให้ UX สมบูรณ์
      await Future.delayed(const Duration(milliseconds: 800));

      if (!mounted) return;

      if (widget.onScanSubmitted != null) {
        widget.onScanSubmitted!(files);
      }
      Navigator.of(context).pop(files);
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  IconData _getFlashIcon() {
    switch (_flashMode) {
      case FlashMode.torch:
        return Icons.highlight_rounded;
      case FlashMode.auto:
        return Icons.flash_auto_rounded;
      case FlashMode.always:
        return Icons.flash_on_rounded;
      case FlashMode.off:
        return Icons.flash_off_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isReviewMode) {
      return _buildReviewScreen();
    }
    return _buildCameraScreen();
  }

  // ===========================================================================
  // 1. หน้ากล้องถ่ายภาพ 3 มุม (Camera View)
  // ===========================================================================
  Widget _buildCameraScreen() {
    final currentAngle = _angles[_currentAngleIndex];
    final capturedCount = _capturedPhotos.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Back Button
                  _buildCircleIconButton(
                    icon: Icons.chevron_left_rounded,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),

                  // Step Progress Badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'ถ่ายภาพช่องปาก ($capturedCount/${_angles.length})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),

                  // Flash Button
                  _buildCircleIconButton(
                    icon: _getFlashIcon(),
                    isActive: _flashMode != FlashMode.off,
                    onTap: _toggleFlash,
                  ),
                ],
              ),
            ),

            // Current Angle Instruction Card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: AppColors.gradprimary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        currentAngle.icon,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentAngle.fullTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            currentAngle.instruction,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Camera Preview Area with Dental Guide Overlay
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildCameraPreviewWidget(),

                      // Mouth / Arch Guide Frame Overlay
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _DentalGuideOverlayPainter(
                            angleIndex: _currentAngleIndex,
                          ),
                        ),
                      ),

                      // Guide Label at bottom of viewfinder
                      Positioned(
                        bottom: 16,
                        left: 24,
                        right: 24,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text(
                              'จัดตำแหน่งฟันให้อยู่ในกรอบเส้นประและมีแสงสว่างเพียงพอ',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 3 Angle Slots Selector Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: List.generate(_angles.length, (index) {
                  final angle = _angles[index];
                  final photo = _capturedPhotos[index];
                  final isSelected = _currentAngleIndex == index;

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: index == 0 ? 0 : 6,
                        right: index == _angles.length - 1 ? 0 : 6,
                      ),
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _currentAngleIndex = index;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 76,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFFAE00FF)
                                  : (photo != null
                                      ? const Color(0xFF16A34A)
                                      : Colors.white30),
                              width: isSelected ? 2.5 : 1.2,
                            ),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (photo != null)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.memory(
                                    photo.bytes,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: photo != null
                                      ? Colors.black.withValues(alpha: 0.35)
                                      : Colors.transparent,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      photo != null
                                          ? Icons.check_circle_rounded
                                          : angle.icon,
                                      size: 22,
                                      color: photo != null
                                          ? const Color(0xFF4ADE80)
                                          : (isSelected
                                              ? Colors.white
                                              : Colors.white70),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${index + 1}. ${angle.shortTitle}',
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : Colors.white70,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),

            // Bottom Camera Action Bar (Gallery, Shutter, Switch Camera / Review)
            Padding(
              padding: const EdgeInsets.only(left: 28, right: 28, bottom: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Pick from Gallery button
                  _buildLabeledActionButton(
                    icon: Icons.photo_library_outlined,
                    label: 'คลังภาพ',
                    onTap: () => _pickFromGallery(),
                  ),

                  // Shutter Button
                  GestureDetector(
                    onTap: _isCameraInitialized
                        ? _takePicture
                        : () => _pickFromGallery(),
                    child: Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.gradprimary,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFAE00FF).withValues(alpha: 0.4),
                            blurRadius: 16,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: _isCapturing
                              ? const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                    color: AppColors.primary,
                                  ),
                                )
                              : Icon(
                                  _isCameraInitialized
                                      ? Icons.camera_alt_rounded
                                      : Icons.upload_file_rounded,
                                  color: AppColors.primary,
                                  size: 32,
                                ),
                        ),
                      ),
                    ),
                  ),

                  // Switch Camera or Review button
                  capturedCount == _angles.length
                      ? _buildLabeledActionButton(
                          icon: Icons.check_circle_outline_rounded,
                          label: 'ดูพรีวิว',
                          highlight: true,
                          onTap: () {
                            setState(() {
                              _isReviewMode = true;
                            });
                          },
                        )
                      : _buildLabeledActionButton(
                          icon: Icons.cameraswitch_outlined,
                          label: 'สลับกล้อง',
                          onTap: _switchCamera,
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraPreviewWidget() {
    if (_isInitializingCamera) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 12),
            Text(
              'กำลังเปิดกล้อง...',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      );
    }

    final controller = _cameraController;
    if (!_isCameraInitialized || controller == null) {
      final currentPhoto = _capturedPhotos[_currentAngleIndex];
      if (currentPhoto != null) {
        return Image.memory(
          currentPhoto.bytes,
          fit: BoxFit.cover,
        );
      }

      return Container(
        color: const Color(0xFF1C1C1E),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.no_photography_outlined,
              color: Colors.white54,
              size: 56,
            ),
            const SizedBox(height: 14),
            Text(
              _cameraError ?? 'ไม่พบกล้องบนอุปกรณ์นี้',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () => _pickFromGallery(),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('เลือกรูปภาพจากคลังภาพ'),
            ),
          ],
        ),
      );
    }

    return CameraPreview(controller);
  }

  // ===========================================================================
  // 2. หน้าตรวจสอบภาพทั้ง 3 มุมก่อนส่งวิเคราะห์ (Review & Confirm Screen)
  // ===========================================================================
  Widget _buildReviewScreen() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Bar
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _isReviewMode = false;
                      });
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFE5E5EA),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 28,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Center(
                      child: Text(
                        'ตรวจสอบภาพถ่าย (3 มุม)',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'ตรวจสอบความคมชัดของภาพถ่ายช่องปากทั้ง 3 มุม ก่อนส่งให้ AI ประมวลผล',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 20),

              // 3 Captured Angle Cards
              Expanded(
                child: ListView.separated(
                  itemCount: _angles.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final angle = _angles[index];
                    final photo = _capturedPhotos[index];

                    return AppCard(
                      padding: const EdgeInsets.all(14),
                      borderRadius: 22,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(0xFF16A34A),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    angle.fullTitle,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _currentAngleIndex = index;
                                    _isReviewMode = false;
                                  });
                                },
                                icon: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 16,
                                  color: AppColors.primary,
                                ),
                                label: const Text(
                                  'ถ่ายใหม่',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox(
                              height: 170,
                              width: double.infinity,
                              child: photo != null
                                  ? Image.memory(
                                      photo.bytes,
                                      fit: BoxFit.cover,
                                    )
                                  : Container(
                                      color: const Color(0xFFF2F2F7),
                                      child: const Center(
                                        child: Text('ยังไม่มีรูปภาพ'),
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Submit to AI Button
              PrimaryAppButton(
                text: _isSubmitting
                    ? 'กำลังส่งประมวลผลด้วย AI...'
                    : 'ส่งวิเคราะห์ด้วย AI',
                padding: const EdgeInsets.symmetric(vertical: 18),
                onPressed: _isSubmitting ? null : _submitScan,
              ),
              const SizedBox(height: 10),

              // Back to Camera Button
              OutlineAppButton(
                text: 'กลับไปหน้ากล้อง',
                padding: const EdgeInsets.symmetric(vertical: 16),
                fontSize: 16,
                onPressed: _isSubmitting
                    ? null
                    : () {
                        setState(() {
                          _isReviewMode = false;
                        });
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCircleIconButton({
    required IconData icon,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.primary
              : Colors.white.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: Colors.white,
          size: 24,
        ),
      ),
    );
  }

  Widget _buildLabeledActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: highlight
                  ? const Color(0xFF16A34A)
                  : Colors.white.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// [_DentalGuideOverlayPainter] วาดกรอบเส้นไกด์นำสายตาสำหรับจัดตำแหน่งฟันแต่ละมุม
class _DentalGuideOverlayPainter extends CustomPainter {
  final int angleIndex;

  const _DentalGuideOverlayPainter({required this.angleIndex});

  @override
  void paint(Canvas canvas, Size size) {
    final overlayPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;

    // กำหนดขนาดกรอบไกด์ตามมุมที่ถ่าย (ด้านหน้าเป็นแนวกว้าง, บน/ล่างเป็นทรงโค้งเกือกม้า)
    final double guideWidth = size.width * 0.78;
    final double guideHeight =
        angleIndex == 0 ? size.height * 0.42 : size.height * 0.56;

    final Rect guideRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: guideWidth,
      height: guideHeight,
    );

    final RRect guideRRect = RRect.fromRectAndRadius(
      guideRect,
      Radius.circular(angleIndex == 0 ? 48 : 80),
    );

    // วาดพื้นหลังมืดรอบนอกกรอบไกด์
    final Path backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final Path holePath = Path()..addRRect(guideRRect);
    final Path combinedPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      holePath,
    );
    canvas.drawPath(combinedPath, overlayPaint);

    // วาดเส้นขอบกรอบไกด์สีขาวม่วง
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    canvas.drawRRect(guideRRect, borderPaint);

    // วาดเส้นกึ่งกลางช่วยเล็งแนวฟัน
    final crosshairPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawLine(
      Offset(guideRect.left + 16, guideRect.center.dy),
      Offset(guideRect.right - 16, guideRect.center.dy),
      crosshairPaint,
    );
    canvas.drawLine(
      Offset(guideRect.center.dx, guideRect.top + 16),
      Offset(guideRect.center.dx, guideRect.bottom - 16),
      crosshairPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DentalGuideOverlayPainter oldDelegate) {
    return oldDelegate.angleIndex != angleIndex;
  }
}

import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/models/tongue_record_model.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/outline_app_button.dart';
import 'package:caries_scan_app/presentation/widgets/primary_app_button.dart';
import 'package:caries_scan_app/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// โหมดการสแกน: ตรวจฟัน (3 มุม) หรือ ตรวจลิ้น (1 มุม)
enum ScanMode {
  teeth,
  tongue,
}

/// ข้อมูลแต่ละมุมของการถ่ายภาพ
class ScanAngleInfo {
  final int index;
  final String shortTitle;
  final String fullTitle;
  final String instruction;
  final bool isHorizontalOval;

  const ScanAngleInfo({
    required this.index,
    required this.shortTitle,
    required this.fullTitle,
    required this.instruction,
    this.isHorizontalOval = false,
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

/// ผลลัพธ์จากการส่งวิเคราะห์ (รองรับทั้งผลตรวจฟันและผลตรวจลิ้น)
class ScanSubmissionResult {
  final RecordModel? teethRecord;
  final TongueRecordModel? tongueRecord;

  const ScanSubmissionResult({
    this.teethRecord,
    this.tongueRecord,
  });
}

/// [CameraScanPage] หน้ากล้องเต็มจอแบบเรียบง่าย พร้อมกรอบไกด์วงรี (รองรับทั้งโหมดฟันและลิ้น)
class CameraScanPage extends StatefulWidget {
  final ScanMode mode;
  final void Function(RecordModel createdRecord)? onScanSubmitted;
  final void Function(TongueRecordModel createdTongueRecord)?
      onTongueScanSubmitted;

  const CameraScanPage({
    this.mode = ScanMode.teeth,
    this.onScanSubmitted,
    this.onTongueScanSubmitted,
    super.key,
  });

  @override
  State<CameraScanPage> createState() => _CameraScanPageState();
}

class _CameraScanPageState extends State<CameraScanPage>
    with WidgetsBindingObserver {
  static const List<ScanAngleInfo> _teethAngles = [
    ScanAngleInfo(
      index: 0,
      shortTitle: 'ด้านหน้า',
      fullTitle: 'ฟันด้านหน้า',
      instruction: 'ยิ้มให้เห็นฟันหน้าในกรอบวงรี',
      isHorizontalOval: true,
    ),
    ScanAngleInfo(
      index: 1,
      shortTitle: 'ฟันบน',
      fullTitle: 'ฟันด้านบน',
      instruction: 'อ้าปากและเงยหน้าเล็กน้อยให้เห็นฟันบน',
    ),
    ScanAngleInfo(
      index: 2,
      shortTitle: 'ฟันล่าง',
      fullTitle: 'ฟันด้านล่าง',
      instruction: 'อ้าปากและก้มหน้าเล็กน้อยให้เห็นฟันล่าง',
    ),
  ];

  static const List<ScanAngleInfo> _tongueAngles = [
    ScanAngleInfo(
      index: 0,
      shortTitle: 'ลิ้น',
      fullTitle: 'ภาพถ่ายลิ้น',
      instruction: 'แลบลิ้นออกมาตรง ๆ ให้อยู่ในกรอบวงรี',
    ),
  ];

  List<ScanAngleInfo> get _angles =>
      widget.mode == ScanMode.tongue ? _tongueAngles : _teethAngles;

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
          _cameraError = 'ไม่พบอุปกรณ์กล้อง สามารถเลือกรูปจากคลังภาพแทนได้';
        });
        return;
      }

      await _setupCameraController(_cameras[_selectedCameraIdx]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _isCameraInitialized = false;
        _cameraError = 'ไม่สามารถเปิดกล้องได้ กรุณาอนุญาตสิทธิ์การใช้กล้อง';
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
      } catch (_) {}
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

      if (_capturedPhotos.length < _angles.length) {
        for (int i = 0; i < _angles.length; i++) {
          if (!_capturedPhotos.containsKey(i)) {
            _currentAngleIndex = i;
            break;
          }
        }
      } else {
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
      try {
        await _cameraController?.setFlashMode(FlashMode.off);
      } catch (_) {}

      final files = List<XFile>.generate(
        _angles.length,
        (index) => _capturedPhotos[index]!.file,
      );

      if (widget.mode == ScanMode.tongue) {
        final createdTongue =
            await ApiService.instance.createTongueRecord(files.first);
        if (!mounted) return;
        widget.onTongueScanSubmitted?.call(createdTongue);
        Navigator.of(context).pop(
          ScanSubmissionResult(tongueRecord: createdTongue),
        );
      } else {
        final createdRecord = await ApiService.instance.createScanRecord(files);
        if (!mounted) return;
        widget.onScanSubmitted?.call(createdRecord);
        Navigator.of(context).pop(
          ScanSubmissionResult(teethRecord: createdRecord),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final cleanMessage = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cleanMessage),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 4),
        ),
      );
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
  // 1. หน้ากล้องเต็มจอแบบคลีน (Full-Screen Native Camera Style)
  // ===========================================================================
  Widget _buildCameraScreen() {
    final currentAngle = _angles[_currentAngleIndex];
    final isMultiAngle = _angles.length > 1;
    final allCaptured = _capturedPhotos.length == _angles.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-screen Camera Preview
          Positioned.fill(
            child: _buildFullScreenCameraPreview(),
          ),

          // 2. Clean Oval Overlay (No crosshair lines)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _OvalGuideOverlayPainter(
                  isHorizontal: currentAngle.isHorizontalOval,
                ),
              ),
            ),
          ),

          // 3. Minimal Floating Controls (Top & Bottom)
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top Bar: Close | Minimal Title Pill | Flash
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildIconControl(
                        icon: Icons.close_rounded,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isMultiAngle
                              ? '${_currentAngleIndex + 1}/${_angles.length}  ${currentAngle.fullTitle}'
                              : currentAngle.fullTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      _buildIconControl(
                        icon: _getFlashIcon(),
                        isActive: _flashMode != FlashMode.off,
                        onTap: _toggleFlash,
                      ),
                    ],
                  ),
                ),

                // Bottom Controls: Instruction + Minimal Pills + Classic Shutter
                Padding(
                  padding: const EdgeInsets.only(
                    left: 28,
                    right: 28,
                    bottom: 24,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Simple 1-line instruction text
                      Text(
                        currentAngle.instruction,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          shadows: [
                            Shadow(
                              color: Colors.black87,
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),

                      // Minimal Angle Selector Pills (only when >1 angle)
                      if (isMultiAngle) ...[
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(_angles.length, (index) {
                            final angle = _angles[index];
                            final isSelected = _currentAngleIndex == index;
                            final isDone = _capturedPhotos.containsKey(index);

                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _currentAngleIndex = index;
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.black.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(16),
                                    border: isDone && !isSelected
                                        ? Border.all(
                                            color: const Color(0xFF4ADE80),
                                            width: 1.2,
                                          )
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isDone) ...[
                                        Icon(
                                          Icons.check_rounded,
                                          size: 13,
                                          color: isSelected
                                              ? Colors.black
                                              : const Color(0xFF4ADE80),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        angle.shortTitle,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.black
                                              : Colors.white,
                                          fontSize: 12,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                      const SizedBox(height: 22),

                      // Camera Action Bar: Gallery | Classic Shutter | Switch Camera / Done
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildIconControl(
                            icon: Icons.photo_library_outlined,
                            size: 48,
                            onTap: () => _pickFromGallery(),
                          ),

                          // Classic Native White Ring Shutter Button
                          GestureDetector(
                            onTap: _isCameraInitialized
                                ? _takePicture
                                : () => _pickFromGallery(),
                            child: Container(
                              width: 74,
                              height: 74,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3.5,
                                ),
                              ),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: _isCapturing
                                    ? const Center(
                                        child: SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Colors.black87,
                                          ),
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),

                          allCaptured
                              ? _buildIconControl(
                                  icon: Icons.check_rounded,
                                  size: 48,
                                  backgroundColor: const Color(0xFF16A34A),
                                  onTap: () {
                                    setState(() {
                                      _isReviewMode = true;
                                    });
                                  },
                                )
                              : _buildIconControl(
                                  icon: Icons.cameraswitch_outlined,
                                  size: 48,
                                  onTap: _switchCamera,
                                ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// แสดงภาพกล้องแบบเต็มหน้าจอ (BoxFit.cover) ไม่บิดเบี้ยวและไม่มีขอบดำ
  Widget _buildFullScreenCameraPreview() {
    if (_isInitializingCamera) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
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
        color: const Color(0xFF141416),
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.no_photography_outlined,
              color: Colors.white38,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              _cameraError ?? 'ไม่พบกล้องบนอุปกรณ์นี้',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13.5),
            ),
          ],
        ),
      );
    }

    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }

    // ในแนวตั้ง (Portrait) previewSize.height คือความกว้าง และ previewSize.width คือความสูง
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: previewSize.height,
          height: previewSize.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  Widget _buildIconControl({
    required IconData icon,
    required VoidCallback onTap,
    bool isActive = false,
    double size = 42,
    Color? backgroundColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor ??
              (isActive
                  ? Colors.white
                  : Colors.black.withValues(alpha: 0.45)),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: isActive && backgroundColor == null
              ? Colors.black
              : Colors.white,
          size: 22,
        ),
      ),
    );
  }

  // ===========================================================================
  // 2. หน้าตรวจสอบภาพก่อนส่งวิเคราะห์ (Review & Confirm Screen)
  // ===========================================================================
  Widget _buildReviewScreen() {
    final isTongue = widget.mode == ScanMode.tongue;
    final reviewTitle = isTongue
        ? 'ตรวจสอบภาพถ่ายลิ้น'
        : 'ตรวจสอบภาพถ่าย (${_angles.length} มุม)';

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                  Expanded(
                    child: Center(
                      child: Text(
                        reviewTitle,
                        style: const TextStyle(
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
              Text(
                isTongue
                    ? 'ตรวจสอบความคมชัดของภาพถ่ายลิ้น ก่อนส่งให้ AI ประมวลผล'
                    : 'ตรวจสอบความคมชัดของภาพถ่ายช่องปากทั้ง ${_angles.length} มุม ก่อนส่งให้ AI ประมวลผล',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 20),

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
                              height: isTongue ? 260 : 170,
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

              PrimaryAppButton(
                text: _isSubmitting
                    ? 'กำลังส่งประมวลผลด้วย AI...'
                    : 'ส่งวิเคราะห์ด้วย AI',
                padding: const EdgeInsets.symmetric(vertical: 18),
                onPressed: _isSubmitting ? null : _submitScan,
              ),
              const SizedBox(height: 10),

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
}

/// [_OvalGuideOverlayPainter] วาดกรอบไกด์ทรงวงรีแบบคลีน (ไม่มีเส้นแกนกากบาท)
class _OvalGuideOverlayPainter extends CustomPainter {
  final bool isHorizontal;

  const _OvalGuideOverlayPainter({required this.isHorizontal});

  @override
  void paint(Canvas canvas, Size size) {
    final scrimPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.32)
      ..style = PaintingStyle.fill;

    final double ovalWidth = isHorizontal ? size.width * 0.80 : size.width * 0.68;
    final double ovalHeight =
        isHorizontal ? size.height * 0.28 : size.height * 0.42;

    final Rect ovalRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.46),
      width: ovalWidth,
      height: ovalHeight,
    );

    final Path backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final Path ovalPath = Path()..addOval(ovalRect);
    final Path combinedPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      ovalPath,
    );

    canvas.drawPath(combinedPath, scrimPaint);

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawOval(ovalRect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _OvalGuideOverlayPainter oldDelegate) {
    return oldDelegate.isHorizontal != isHorizontal;
  }
}

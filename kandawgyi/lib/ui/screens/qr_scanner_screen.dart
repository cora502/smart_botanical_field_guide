import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../logic/qr/qr_scanner_cubit.dart';
import '../../logic/qr/qr_scanner_state.dart';
import '../../repositories/plant_repository.dart';
import '../../services/qr_image_decoder.dart';
import '../widgets/ai_identify_helper.dart';
import 'plant_detail_screen.dart';

/// QR Code ဖတ်ပြီး အပင်အသေးစိတ်သို့ ချိတ်ဆက်ပေးသော စာမျက်နှာ (FR-01)။
class QrScannerScreen extends StatelessWidget {
  const QrScannerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => QrScannerCubit(context.read<PlantRepository>()),
      child: const _QrScannerView(),
    );
  }
}

class _QrScannerView extends StatefulWidget {
  const _QrScannerView();

  @override
  State<_QrScannerView> createState() => _QrScannerViewState();
}

class _QrScannerViewState extends State<_QrScannerView>
    with WidgetsBindingObserver {
  late final MobileScannerController _controller;
  final ImagePicker _imagePicker = ImagePicker();
  bool _handlingResult = false;
  bool _analyzingImage = false;
  bool _hasCameraError = false;
  MobileScannerErrorCode? _cameraErrorCode;
  String? _cameraErrorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      MobileScannerPlatform.instance
        ..setWebBarcodeReader(WebBarcodeReader.zxingJs)
        ..setBarcodeLibraryScriptUrl('js/zxing-library.min.js');
    }
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode],
      torchEnabled: false,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_hasCameraError || !_controller.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_startCamera());
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        unawaited(_stopCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    super.dispose();
  }

  Future<void> _startCamera() async {
    try {
      await _controller.start();
    } on MobileScannerException catch (error, stackTrace) {
      debugPrint(
        'Camera start failed (${error.errorCode.name}): '
        '${error.errorDetails?.message ?? error}\n$stackTrace',
      );
      if (mounted) {
        setState(() {
          _hasCameraError = true;
          _cameraErrorCode = error.errorCode;
          _cameraErrorMessage = error.errorDetails?.message;
        });
      }
    } catch (error, stackTrace) {
      debugPrint('Camera start failed: $error\n$stackTrace');
      if (mounted && !_hasCameraError) {
        setState(() {
          _hasCameraError = true;
          _cameraErrorCode = MobileScannerErrorCode.genericError;
          _cameraErrorMessage = error.toString();
        });
      }
    }
  }

  Future<void> _resumeCameraIfAllowed() async {
    if (_hasCameraError) return;
    await _startCamera();
  }

  Future<void> _retryCamera() async {
    if (!mounted) return;
    setState(() {
      _hasCameraError = false;
      _cameraErrorCode = null;
      _cameraErrorMessage = null;
    });
    await _startCamera();
  }

  Future<void> _stopCamera() async {
    try {
      await _controller.stop();
    } catch (error) {
      debugPrint('Camera stop ignored: $error');
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handlingResult || _hasCameraError) {
      return;
    }
    final cubit = context.read<QrScannerCubit>();
    if (cubit.state.isBusy || cubit.state.isFound) return;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.trim().isNotEmpty) {
        cubit.handleCode(value);
        break;
      }
    }
  }

  Future<void> _handleStateChange(
    BuildContext context,
    QrScannerState state,
  ) async {
    if (state.isFound && state.plant != null && !_handlingResult) {
      _handlingResult = true;
      await _stopCamera();
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlantDetailScreen(plant: state.plant!),
        ),
      );
      if (!context.mounted) return;
      context.read<QrScannerCubit>().reset();
      _handlingResult = false;
      if (!_hasCameraError) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        await _startCamera();
      }
      return;
    }

    if (state.hasError && !_handlingResult) {
      _handlingResult = true;
      await _stopCamera();
      if (!context.mounted) return;
      final strings = context.strings;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.error_outline_rounded,
            color: AppColors.danger,
            size: 34,
          ),
          title: Text(
            state.status == QrScannerStatus.invalid
                ? strings.invalidQr
                : strings.scanQr,
          ),
          content: Text(
            state.messageMy != null || state.messageEn != null
                ? context.tr(
                    state.messageMy ?? strings.invalidQrDesc,
                    state.messageEn ?? strings.invalidQrDesc,
                  )
                : strings.invalidQrDesc,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.close),
            ),
          ],
        ),
      );
      if (!context.mounted) return;
      context.read<QrScannerCubit>().reset();
      _handlingResult = false;
      await _resumeCameraIfAllowed();
    }
  }

  void _openAiIdentify() {
    startAiPlantIdentify(
      context,
      beforePick: _stopCamera,
      onResume: _resumeCameraIfAllowed,
    );
  }

  Future<void> _manualEntry() async {
    final controller = TextEditingController();
    final cubit = context.read<QrScannerCubit>();
    const sampleCodes = ['orchid_01', 'rose_01', 'med_01', 'water_01'];
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final strings = dialogContext.strings;
        return AlertDialog(
          title: Text(strings.scanQr),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.none,
                decoration: InputDecoration(
                  hintText: 'orchid_01',
                  labelText: strings.qrCode,
                ),
                onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
              ),
              const SizedBox(height: 12),
              Text(
                dialogContext.tr('နမူနာ QR ကုဒ်များ', 'Sample QR codes'),
                style: Theme.of(dialogContext).textTheme.labelSmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final sample in sampleCodes)
                    ActionChip(
                      label: Text(
                        sample,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(sample),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(strings.scanQr),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || code == null || code.trim().isEmpty) return;
    await _stopCamera();
    if (!mounted) return;
    await cubit.handleCode(code);
  }

  Future<void> _pickQrPhoto() async {
    if (_handlingResult || _analyzingImage) return;
    final cubit = context.read<QrScannerCubit>();
    try {
      final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;

      setState(() => _analyzingImage = true);
      await _stopCamera();

      String? rawValue;
      if (kIsWeb) {
        final bytes = await picked.readAsBytes();
        rawValue = await decodeQrFromImageBytes(
          bytes,
          mimeType: picked.mimeType,
        );
      } else {
        final capture = await _controller.analyzeImage(
          picked.path,
          formats: const [BarcodeFormat.qrCode],
        );
        if (capture != null) {
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue?.trim();
            if (value != null && value.isNotEmpty) {
              rawValue = value;
              break;
            }
          }
        }
      }

      if (!mounted) return;
      setState(() => _analyzingImage = false);

      if (rawValue != null && rawValue.isNotEmpty) {
        debugPrint('QR image decoded raw value: $rawValue');
        await cubit.handleCode(rawValue);
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'ရွေးချယ်ထားသော ဓာတ်ပုံတွင် QR Code မတွေ့ပါ။',
                'No QR code was detected in the selected photo.',
              ),
            ),
          ),
        );
      await _resumeCameraIfAllowed();
    } catch (error, stackTrace) {
      debugPrint('QR image decode failed: $error\n$stackTrace');
      if (!mounted) return;
      setState(() => _analyzingImage = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'ဓာတ်ပုံမှ QR Code ဖတ်ရှု၍ မရပါ။',
                'Unable to read a QR code from this photo.',
              ),
            ),
          ),
        );
      await _resumeCameraIfAllowed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;

    return BlocListener<QrScannerCubit, QrScannerState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.rawCode != current.rawCode,
      listener: _handleStateChange,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              fit: BoxFit.cover,
              errorBuilder: (context, error) {
                debugPrint(
                  'MobileScanner errorBuilder (${error.errorCode.name}): '
                  '${error.errorDetails?.message ?? error}',
                );
                if (!_hasCameraError || _cameraErrorCode != error.errorCode) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _hasCameraError = true;
                        _cameraErrorCode = error.errorCode;
                        _cameraErrorMessage = error.errorDetails?.message;
                      });
                    }
                  });
                }
                return const ColoredBox(color: Color(0xFF122015));
              },
            ),
            if (_hasCameraError)
              ColoredBox(
                color: const Color(0xFF122015),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                        child: Row(
                          children: [
                            _CircleButton(
                              icon: Icons.arrow_back_rounded,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _CameraError(
                          errorCode: _cameraErrorCode,
                          errorMessage: _cameraErrorMessage,
                          onAiIdentify: _openAiIdentify,
                          onPickPhoto: _pickQrPhoto,
                          onManualEntry: _manualEntry,
                          onRetry: _retryCamera,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              const IgnorePointer(
                child: CustomPaint(painter: _ScannerOverlayPainter()),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                      child: Row(
                        children: [
                          _CircleButton(
                            icon: Icons.arrow_back_rounded,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          const Spacer(),
                          _CircleButton(
                            icon: Icons.photo_library_outlined,
                            onTap: _pickQrPhoto,
                          ),
                          const SizedBox(width: 8),
                          _CircleButton(
                            icon: Icons.flashlight_on_outlined,
                            onTap: () async {
                              try {
                                await _controller.toggleTorch();
                                if (!mounted) return;
                                setState(() {});
                              } catch (error) {
                                debugPrint('Torch toggle failed: $error');
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      context.tr(
                                        'ဤစက်ပစ္စည်းတွင် မီးမလင်းနိုင်ပါ။',
                                        'Flashlight is not available on this device.',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      margin: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.qr_code_scanner_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                          const SizedBox(height: 9),
                          Text(
                            strings.scanInstruction,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: _openAiIdentify,
                                icon: const Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 17,
                                ),
                                label: const Text('Identify Plant (AI)'),
                              ),
                              FilledButton.icon(
                                onPressed: _pickQrPhoto,
                                icon: const Icon(
                                  Icons.photo_library_outlined,
                                  size: 17,
                                ),
                                label: Text(
                                  context.tr(
                                    'QR ဓာတ်ပုံထည့်ရန်',
                                    'Upload QR photo',
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _manualEntry,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.4),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.keyboard_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  context.tr(
                                    'ကုဒ်ကို ကိုယ်တိုင်ရိုက်ထည့်ရန်',
                                    'Enter code manually',
                                  ),
                                ),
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
            BlocBuilder<QrScannerCubit, QrScannerState>(
              builder: (context, state) {
                if (!state.isBusy && !_analyzingImage) {
                  return const SizedBox.shrink();
                }
                return Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(strings.validating),
                          if (state.rawCode.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                state.rawCode,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: AppColors.textSecondary),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({
    required this.errorCode,
    required this.errorMessage,
    required this.onAiIdentify,
    required this.onPickPhoto,
    required this.onManualEntry,
    required this.onRetry,
  });

  final MobileScannerErrorCode? errorCode;
  final String? errorMessage;
  final VoidCallback onAiIdentify;
  final VoidCallback onPickPhoto;
  final VoidCallback onManualEntry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isPermissionDenied =
        errorCode == MobileScannerErrorCode.permissionDenied;
    final isUnsupported = errorCode == MobileScannerErrorCode.unsupported;
    final title = isPermissionDenied
        ? context.strings.cameraPermission
        : isUnsupported
            ? context.tr(
                'ဤစက်ပစ္စည်း သို့မဟုတ် Browser တွင် ကင်မရာကို အသုံးမပြုနိုင်ပါ။',
                'Camera is not available or supported on this browser/device.',
              )
            : context.tr(
                'ကင်မရာ စတင်ဖွင့်၍ မရပါ။',
                'Unable to initialize the camera.',
              );
    final subtitle = isPermissionDenied
        ? context.tr(
            'Telegram / Messenger ကဲ့သို့ In-App Browser ဖြင့် ဖွင့်ထားပါက Safari သို့မဟုတ် Chrome အစစ်တွင် ပြန်ဖွင့်ပါ။',
            'If opened in an in-app browser (e.g. Telegram/Messenger), please open in Safari or Chrome.',
          )
        : (errorMessage != null && errorMessage!.trim().isNotEmpty)
            ? errorMessage!
            : context.tr(
                'အင်တာနက်မရှိချိန်တွင် QR ဓာတ်ပုံထည့်ခြင်း သို့မဟုတ် ကုဒ်ကို ကိုယ်တိုင်ရိုက်ထည့်ခြင်းကို အသုံးပြုနိုင်ပါသည်။',
                'You can still upload a QR photo or enter the code manually.',
              );

    return Container(
      color: const Color(0xFF122015),
      padding: const EdgeInsets.all(28),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: Colors.white70,
                size: 56,
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: onAiIdentify,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Identify Plant (AI)'),
                  ),
                  FilledButton.icon(
                    onPressed: onPickPhoto,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(
                      context.tr('QR ဓာတ်ပုံထည့်ရန်', 'Upload QR photo'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: onManualEntry,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                    ),
                    icon: const Icon(Icons.keyboard_rounded, size: 18),
                    label: Text(
                      context.tr(
                        'ကုဒ်ကို ကိုယ်တိုင်ရိုက်ထည့်ရန်',
                        'Enter code manually',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onRetry,
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.tr('ကင်မရာ ပြန်စမ်းရန်', 'Retry camera')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ကင်မရာမျက်နှာပြင်အပေါ် Scan Frame နှင့် အမှောင်ထည့်သော Painter။
class _ScannerOverlayPainter extends CustomPainter {
  const _ScannerOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final frameWidth = size.width * 0.68;
    final frameRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.44),
      width: frameWidth,
      height: frameWidth,
    );
    final radius = Radius.circular(frameWidth * 0.09);
    final cutout = RRect.fromRectAndRadius(frameRect, radius);

    final fullPath = Path()..addRect(Offset.zero & size);
    final cutoutPath = Path()..addRRect(cutout);
    final overlay = Path.combine(
      PathOperation.difference,
      fullPath,
      cutoutPath,
    );
    canvas.drawPath(
      overlay,
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = AppColors.accent
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(cutout, borderPaint);

    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = Colors.white
      ..strokeCap = StrokeCap.round;
    const cornerLength = 24.0;
    final corners = <(Offset, Offset, Offset)>[
      (
        cutout.outerRect.topLeft,
        cutout.outerRect.topLeft.translate(cornerLength, 0),
        cutout.outerRect.topLeft.translate(0, cornerLength),
      ),
      (
        cutout.outerRect.topRight,
        cutout.outerRect.topRight.translate(-cornerLength, 0),
        cutout.outerRect.topRight.translate(0, cornerLength),
      ),
      (
        cutout.outerRect.bottomLeft,
        cutout.outerRect.bottomLeft.translate(cornerLength, 0),
        cutout.outerRect.bottomLeft.translate(0, -cornerLength),
      ),
      (
        cutout.outerRect.bottomRight,
        cutout.outerRect.bottomRight.translate(-cornerLength, 0),
        cutout.outerRect.bottomRight.translate(0, -cornerLength),
      ),
    ];
    for (final (origin, horizontal, vertical) in corners) {
      canvas.drawLine(origin, horizontal, cornerPaint);
      canvas.drawLine(origin, vertical, cornerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../constants/app_colors.dart';
import '../../repositories/plant_repository.dart';
import '../../services/api_exception.dart';
import '../screens/plant_detail_screen.dart';

/// Opens a bottom sheet for AI plant identification via camera or gallery.
Future<void> startAiPlantIdentify(
  BuildContext context, {
  Future<void> Function()? beforePick,
  Future<void> Function()? onResume,
}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (sheetContext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Identify Plant (AI)',
                        style: Theme.of(sheetContext).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Take a close, clear photo or choose from gallery.',
                        style: Theme.of(sheetContext).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.divider),
              ),
              leading: const Icon(
                Icons.camera_alt_rounded,
                color: AppColors.primary,
              ),
              title: const Text(
                'Take Photo (Camera)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.divider),
              ),
              leading: const Icon(
                Icons.photo_library_rounded,
                color: AppColors.secondary,
              ),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      );
    },
  );

  if (source == null || !context.mounted) return;

  final picker = ImagePicker();
  XFile? picked;
  try {
    await beforePick?.call();
    picked = await picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1024,
    );
  } catch (_) {
    if (!context.mounted) return;
    _showErrorSnack(
      context,
      'Unable to access camera or gallery on this device.',
    );
    await onResume?.call();
    return;
  }

  if (picked == null) {
    await onResume?.call();
    return;
  }
  if (!context.mounted) return;

  final repository = context.read<PlantRepository>();
  final navigator = Navigator.of(context);
  var loadingOpen = true;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 18),
            Expanded(
              child: Text(
                'Identifying plant...',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void closeLoading() {
    if (loadingOpen && navigator.canPop()) {
      loadingOpen = false;
      navigator.pop();
    }
  }

  try {
    final result = await repository.identifyPlant(picked);
    closeLoading();
    if (!context.mounted) return;

    if (result.recognized && result.plant != null) {
      final confidencePct = (result.confidence * 100).round();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Matched with $confidencePct% confidence'),
            duration: const Duration(seconds: 3),
          ),
        );
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PlantDetailScreen(plant: result.plant!),
        ),
      );
      await onResume?.call();
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.search_off_rounded,
          color: AppColors.warning,
          size: 34,
        ),
        title: const Text('Plant Not Recognized'),
        content: const Text(
          'Plant not recognized. Please try a closer, clearer photo.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    await onResume?.call();
  } on ApiException catch (error) {
    closeLoading();
    if (!context.mounted) return;
    final message = error.isOffline
        ? 'You are offline. Connect to the internet to use AI plant identification.'
        : error.messageEn;
    _showErrorSnack(context, message);
    await onResume?.call();
  } catch (_) {
    closeLoading();
    if (!context.mounted) return;
    _showErrorSnack(
      context,
      'Could not identify plant right now. Please try again.',
    );
    await onResume?.call();
  }
}

void _showErrorSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.danger,
      ),
    );
}

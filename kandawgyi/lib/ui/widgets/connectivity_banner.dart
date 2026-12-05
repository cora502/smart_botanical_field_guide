import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';

/// အော့ဖ်လိုင်းအခြေအနေကို အပေါ်ဆုံးတွင် ပြသနေသော Banner။
class ConnectivityBanner extends StatelessWidget {
  const ConnectivityBanner({
    super.key,
    required this.isOffline,
    this.isSyncing = false,
  });

  final bool isOffline;
  final bool isSyncing;

  @override
  Widget build(BuildContext context) {
    final show = isOffline || isSyncing;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: show
          ? Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isOffline
                    ? AppColors.offline.withValues(alpha: 0.1)
                    : AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isOffline
                      ? AppColors.offline.withValues(alpha: 0.25)
                      : AppColors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  if (isOffline)
                    const Icon(
                      Icons.cloud_off_rounded,
                      size: 18,
                      color: AppColors.offline,
                    )
                  else
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isOffline
                          ? context.strings.offlineBanner
                          : context.strings.syncing,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: isOffline
                            ? AppColors.offline
                            : AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

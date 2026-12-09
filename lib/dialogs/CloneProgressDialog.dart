import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/ThemeService.dart';
import '../core/Localization.dart';

class CloneProgress {
  final String message;
  final double? value;

  const CloneProgress(this.message, this.value);
}

class CloneProgressDialog extends StatelessWidget {
  final ValueListenable<CloneProgress> progress;

  const CloneProgressDialog({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.all(24),
        backgroundColor: ThemeService.instance.palette.value.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: const Color(0x33000000),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: ValueListenableBuilder<CloneProgress>(
              valueListenable: progress,
              builder: (context, value, _) {
                final double? fraction = value.value;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(LocalizationService.instance.t('Cloning repository'),
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      value.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                    SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 7,
                        backgroundColor:
                            ThemeService.instance.palette.value.surfaceAlt,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          ThemeService.instance.palette.value.accent,
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(LocalizationService.instance.t('This may take a while.'),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: ThemeService.instance.palette.value.muted,
                            ),
                          ),
                        ),
                        Text(
                          fraction == null
                              ? ''
                              : '${(fraction * 100).round()}%',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: ThemeService.instance.palette.value.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

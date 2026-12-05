import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../translation/data/tanglish_converter_service.dart';

/// Compact "த" button inside the chat composer that converts Romanized
/// Tanglish text into natural Tamil script (தமிழ்) in-place.
class TanglishConvertButton extends ConsumerStatefulWidget {
  const TanglishConvertButton({
    super.key,
    required this.controller,
    required this.onTextUpdated,
    required this.onFeedback,
  });

  final TextEditingController controller;
  final VoidCallback onTextUpdated;
  final void Function(String message) onFeedback;

  @override
  ConsumerState<TanglishConvertButton> createState() =>
      _TanglishConvertButtonState();
}

class _TanglishConvertButtonState extends ConsumerState<TanglishConvertButton> {
  bool _isConverting = false;

  Future<void> _convert() async {
    final raw = widget.controller.text.trim();
    if (raw.isEmpty) {
      widget.onFeedback('Type Tanglish first (e.g. "eppadi irukka")');
      return;
    }
    if (_isConverting) return;

    setState(() => _isConverting = true);
    try {
      final result =
          await ref.read(tanglishConverterServiceProvider).convert(raw);
      if (!mounted) return;
      if (result.tamilText != raw) {
        widget.controller.value = TextEditingValue(
          text: result.tamilText,
          selection: TextSelection.collapsed(offset: result.tamilText.length),
        );
        widget.onTextUpdated();
      } else {
        widget.onFeedback('Already in Tamil or no Tanglish words detected');
      }
    } catch (e) {
      if (mounted) widget.onFeedback('Tanglish conversion failed: $e');
    } finally {
      if (mounted) setState(() => _isConverting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: 'Convert Tanglish → தமிழ்',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _convert,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.cyan.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: AppColors.cyan.withValues(alpha: 0.45),
            ),
          ),
          child: _isConverting
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  'த',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.cyan,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
    );
  }
}

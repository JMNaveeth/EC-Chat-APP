import 'package:flutter/material.dart';

import '../constants/app_languages.dart';
import '../theme/app_colors.dart';

/// Opens a searchable modal bottom sheet to pick a preferred language.
Future<AppLanguage?> showLanguagePickerSheet(
  BuildContext context, {
  required String selectedCode,
}) {
  return showModalBottomSheet<AppLanguage>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _LanguagePickerContent(selectedCode: selectedCode),
  );
}

class _LanguagePickerContent extends StatefulWidget {
  const _LanguagePickerContent({required this.selectedCode});

  final String selectedCode;

  @override
  State<_LanguagePickerContent> createState() => _LanguagePickerContentState();
}

class _LanguagePickerContentState extends State<_LanguagePickerContent> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalizedQuery = _query.trim().toLowerCase();
    final filtered = kSupportedLanguages.where((lang) {
      if (normalizedQuery.isEmpty) return true;
      return lang.name.toLowerCase().contains(normalizedQuery) ||
          lang.nativeName.toLowerCase().contains(normalizedQuery) ||
          lang.code.toLowerCase().contains(normalizedQuery);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Preferred Language',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'Search language (e.g. Tamil, English, 日本語)...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final lang = filtered[index];
                  final isSelected = lang.code == widget.selectedCode;
                  return ListTile(
                    onTap: () => Navigator.of(context).pop(lang),
                    leading: Text(
                      lang.flag,
                      style: const TextStyle(fontSize: 24),
                    ),
                    title: Text(
                      lang.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('${lang.nativeName} • ${lang.code.toUpperCase()}'),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.emerald,
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

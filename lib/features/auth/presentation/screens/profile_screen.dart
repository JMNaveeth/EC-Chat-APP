import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_mode_provider.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/language_picker_sheet.dart';
import '../../domain/models/user_profile.dart';
import '../providers/auth_notifier.dart';
import '../widgets/profile_qr_modal.dart';

/// Profile screen with Hero avatar upload, EC-XXXXXXXX badge, QR modal,
/// preferred language switcher, theme toggle, and Sign Out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  void _showMessage(BuildContext context, String text, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: isError ? AppColors.rose : null,
        ),
      );
  }

  Future<void> _pickAndUploadAvatar(BuildContext context, WidgetRef ref) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final ext = picked.name.contains('.')
        ? picked.name.split('.').last
        : 'jpg';
    try {
      await ref.read(authNotifierProvider.notifier).uploadAndUpdateAvatar(
            bytes: bytes,
            fileExtension: ext,
          );
      if (context.mounted) _showMessage(context, 'Profile photo updated.');
    } catch (error) {
      if (context.mounted) _showMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile,
  ) async {
    final controller = TextEditingController(text: profile.name);
    final updatedName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Update Display Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Display Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updatedName == null || updatedName.length < 2) return;
    try {
      await ref
          .read(authNotifierProvider.notifier)
          .updateProfile(name: updatedName);
      if (context.mounted) _showMessage(context, 'Display name updated.');
    } catch (error) {
      if (context.mounted) _showMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _changeLanguage(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile,
  ) async {
    final chosen = await showLanguagePickerSheet(
      context,
      selectedCode: profile.preferredLanguage,
    );
    if (chosen == null || chosen.code == profile.preferredLanguage) return;
    try {
      await ref
          .read(authNotifierProvider.notifier)
          .updateProfile(preferredLanguage: chosen.code);
      if (context.mounted) {
        _showMessage(context, 'Language set to ${chosen.name}.');
      }
    } catch (error) {
      if (context.mounted) _showMessage(context, error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider);
    final profile = authState.profile;
    final themeMode = ref.watch(themeModeProvider);
    final theme = Theme.of(context);

    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final lang = languageByCode(profile.preferredLanguage);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GlassCard(
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    Hero(
                      tag: 'profile-avatar-${profile.id}',
                      child: CircleAvatar(
                        radius: 48,
                        backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                        backgroundImage: profile.profileImageUrl != null &&
                                profile.profileImageUrl!.isNotEmpty
                            ? CachedNetworkImageProvider(profile.profileImageUrl!)
                            : null,
                        child: profile.profileImageUrl == null ||
                                profile.profileImageUrl!.isEmpty
                            ? Text(
                                profile.initials,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cyan,
                                ),
                              )
                            : null,
                      ),
                    ),
                    Material(
                      color: AppColors.indigo,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Change photo',
                        iconSize: 18,
                        color: Colors.white,
                        onPressed: authState.isBusy
                            ? null
                            : () => _pickAndUploadAvatar(context, ref),
                        icon: const Icon(Icons.camera_alt_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        profile.name.isEmpty ? 'EC User' : profile.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit name',
                      onPressed: authState.isBusy
                          ? null
                          : () => _editName(context, ref, profile),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ],
                ),
                Text(
                  profile.email,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.copy_rounded, size: 16),
                      label: Text(
                        profile.profileId,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: profile.profileId),
                        );
                        if (context.mounted) {
                          _showMessage(context, 'Copied ${profile.profileId}');
                        }
                      },
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => showProfileQrModal(context, profile),
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: const Text('QR Code'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Text(lang.flag, style: const TextStyle(fontSize: 22)),
                  title: const Text('Preferred Language'),
                  subtitle: Text('${lang.name} (${lang.nativeName})'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: authState.isBusy
                      ? null
                      : () => _changeLanguage(context, ref, profile),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    themeMode == ThemeMode.dark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                  ),
                  title: const Text('Dark Obsidian Theme'),
                  subtitle: Text(
                    themeMode == ThemeMode.dark
                        ? 'Nexus-WhatsApp Glass Dark'
                        : 'Clean Light Mode',
                  ),
                  value: themeMode == ThemeMode.dark,
                  onChanged: (_) =>
                      ref.read(themeModeProvider.notifier).toggleTheme(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.rose,
              side: const BorderSide(color: AppColors.rose),
              minimumSize: const Size(0, 48),
            ),
            onPressed: authState.isBusy
                ? null
                : () => ref.read(authNotifierProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}

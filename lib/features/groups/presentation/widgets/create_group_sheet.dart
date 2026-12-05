import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/domain/models/user_profile.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../friends/presentation/providers/friends_notifier.dart';
import '../../domain/models/group_models.dart';
import '../providers/groups_notifier.dart';

/// Opens a bottom sheet to create a multilingual auto-translate group.
Future<ChatGroup?> showCreateGroupSheet(BuildContext context) {
  return showModalBottomSheet<ChatGroup>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _CreateGroupSheet(),
  );
}

class _CreateGroupSheet extends ConsumerStatefulWidget {
  const _CreateGroupSheet();

  @override
  ConsumerState<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends ConsumerState<_CreateGroupSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final Set<String> _selectedIds = {};
  bool _isSubmitting = false;

  static const List<UserProfile> _previewFriends = [
    UserProfile(
      id: 'preview-peer-1',
      profileId: 'EC-TAMIL001',
      email: 'arjun@ec.chat',
      name: 'Arjun Kumar',
      preferredLanguage: 'ta',
      isOnline: true,
    ),
    UserProfile(
      id: 'preview-peer-2',
      profileId: 'EC-TOKYO002',
      email: 'aiko@ec.chat',
      name: 'Aiko Tanaka',
      preferredLanguage: 'ja',
    ),
    UserProfile(
      id: 'preview-peer-3',
      profileId: 'EC-MADRID03',
      email: 'carlos@ec.chat',
      name: 'Carlos Rivera',
      preferredLanguage: 'es',
    ),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit(List<UserProfile> candidates) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a group name')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final selected =
          candidates.where((f) => _selectedIds.contains(f.id)).toList();
      final created = await ref.read(groupsNotifierProvider.notifier).createGroup(
            name: name,
            description: _descController.text.trim(),
            selectedFriends: selected,
          );
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to create group: $e'),
            backgroundColor: AppColors.rose,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPreview = ref.watch(
      authNotifierProvider.select((s) => s.isPreviewMode),
    );
    final friends = ref.watch(friendsNotifierProvider.select((s) => s.friends));
    final candidates =
        friends.isNotEmpty ? friends : (isPreview ? _previewFriends : <UserProfile>[]);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'New Multilingual Group',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Every member automatically reads messages in their preferred language.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Group Name',
              hintText: 'e.g. College Squad / Family',
              prefixIcon: Icon(Icons.groups_rounded),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descController,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Add Members (${_selectedIds.length} selected)',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: candidates.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No friends yet — you can still create a group and invite later.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: candidates.length,
                    itemBuilder: (context, index) {
                      final friend = candidates[index];
                      final checked = _selectedIds.contains(friend.id);
                      final lang = languageByCode(friend.preferredLanguage);
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text(friend.name),
                        subtitle: Text('${lang.flag} ${lang.name}'),
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedIds.add(friend.id);
                            } else {
                              _selectedIds.remove(friend.id);
                            }
                          });
                        },
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _isSubmitting ? null : () => _submit(candidates),
            icon: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_isSubmitting ? 'Creating...' : 'Create Group'),
          ),
        ],
      ),
    );
  }
}

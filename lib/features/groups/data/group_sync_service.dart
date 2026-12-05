import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/domain/models/user_profile.dart';
import '../domain/models/group_models.dart';

/// Batched Supabase queries for [GroupRepository] (zero N+1 queries).
Future<List<ChatGroup>> fetchGroupsRemote(
  SupabaseClient client,
  String currentUserId,
) async {
  final myRows = await client
      .from('group_members')
      .select('group_id')
      .eq('user_id', currentUserId);
  final groupIds = (myRows as List)
      .map((r) => r['group_id'] as String)
      .toSet()
      .toList();
  if (groupIds.isEmpty) return const [];

  final groupRows =
      await client.from('groups').select().inFilter('id', groupIds);
  final memberRows = await client
      .from('group_members')
      .select('group_id, user_id, role')
      .inFilter('group_id', groupIds);

  final userIds = (memberRows as List)
      .map((r) => r['user_id'] as String)
      .toSet()
      .toList();
  final profileMap = <String, UserProfile>{};
  if (userIds.isNotEmpty) {
    final profiles =
        await client.from('profiles').select().inFilter('id', userIds);
    for (final raw in profiles as List) {
      final p = UserProfile.fromJson(Map<String, dynamic>.from(raw as Map));
      profileMap[p.id] = p;
    }
  }

  final latestMsgRows = await client
      .from('group_messages')
      .select()
      .inFilter('group_id', groupIds)
      .order('created_at', ascending: false)
      .limit(groupIds.length * 4);
  final latestByGroup = <String, Map<String, dynamic>>{};
  for (final raw in latestMsgRows as List) {
    final row = Map<String, dynamic>.from(raw as Map);
    latestByGroup.putIfAbsent(row['group_id'] as String, () => row);
  }

  final membersByGroup = <String, List<GroupMember>>{};
  for (final raw in memberRows) {
    final gid = raw['group_id'] as String;
    final uid = raw['user_id'] as String;
    final profile = profileMap[uid];
    membersByGroup.putIfAbsent(gid, () => []).add(
          GroupMember(
            userId: uid,
            displayName: profile?.name ?? 'Member',
            preferredLanguage: profile?.preferredLanguage ?? 'en',
            avatarUrl: profile?.profileImageUrl,
            role: (raw['role'] as String?) ?? 'member',
          ),
        );
  }

  return (groupRows as List).map((raw) {
    final g = Map<String, dynamic>.from(raw as Map);
    final gid = g['id'] as String;
    final latest = latestByGroup[gid];
    final senderProfile =
        latest != null ? profileMap[latest['sender_id'] as String] : null;
    return ChatGroup(
      id: gid,
      name: (g['name'] as String?) ?? 'Group',
      description: (g['description'] as String?) ?? '',
      avatarUrl: g['avatar_url'] as String?,
      createdBy: (g['created_by'] as String?) ?? '',
      members: membersByGroup[gid] ?? const [],
      lastMessageText: (latest?['content'] as String?) ?? 'Group created',
      lastMessageSenderName: senderProfile?.name,
      lastMessageAt: DateTime.tryParse(
            (latest?['created_at'] as String?) ??
                (g['updated_at'] as String?) ??
                '',
          )?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }).toList()
    ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
}

Future<List<GroupMessage>> fetchGroupMessagesRemote(
  SupabaseClient client,
  String groupId, {
  Map<String, GroupMember> memberMap = const {},
}) async {
  final rows = await client
      .from('group_messages')
      .select()
      .eq('group_id', groupId)
      .order('created_at', ascending: true)
      .limit(150);

  return (rows as List).map((raw) {
    final row = Map<String, dynamic>.from(raw as Map);
    final member = memberMap[row['sender_id'] as String];
    return GroupMessage.fromSupabase(
      row,
      senderName: member?.displayName,
      senderLanguage: member?.preferredLanguage,
    );
  }).toList();
}

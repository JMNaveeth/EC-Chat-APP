import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../../../core/utils/uuid_v4.dart';

/// Exception thrown when compressing or uploading chat media fails.
class MediaUploadFailure implements Exception {
  const MediaUploadFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Compresses images and uploads chat media to Supabase Storage (`chat_media`).
class MediaUploadService {
  MediaUploadService([this._injectedClient]);

  final SupabaseClient? _injectedClient;

  static const String bucketName = 'chat_media';

  SupabaseClient get _client {
    if (_injectedClient != null) return _injectedClient;
    if (!EnvConfig.isSupabaseConfigured) {
      throw const MediaUploadFailure('Supabase is not configured.');
    }
    return Supabase.instance.client;
  }

  /// Compresses an image to ~1600px max dimension and quality 75.
  Future<Uint8List> compressImage(Uint8List bytes) async {
    try {
      final result = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: 1600,
        minHeight: 1600,
        quality: 75,
        format: CompressFormat.jpeg,
      );
      return result.isNotEmpty ? result : bytes;
    } catch (_) {
      return bytes;
    }
  }

  Future<String> uploadImage({
    required String userId,
    required Uint8List bytes,
  }) async {
    final compressed = await compressImage(bytes);
    final path =
        '$userId/images/${DateTime.now().millisecondsSinceEpoch}_${generateUuidV4()}.jpg';
    return _uploadBytes(
      objectPath: path,
      bytes: compressed,
      contentType: 'image/jpeg',
    );
  }

  Future<String> uploadAudio({
    required String userId,
    required Uint8List bytes,
    String extension = 'm4a',
  }) async {
    final safeExt = extension.replaceAll('.', '').toLowerCase();
    final ext = safeExt.isEmpty ? 'm4a' : safeExt;
    final path =
        '$userId/audio/${DateTime.now().millisecondsSinceEpoch}_${generateUuidV4()}.$ext';
    return _uploadBytes(
      objectPath: path,
      bytes: bytes,
      contentType: ext == 'wav' ? 'audio/wav' : 'audio/mp4',
    );
  }

  Future<String> uploadFile({
    required String userId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        '$userId/files/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    return _uploadBytes(
      objectPath: path,
      bytes: bytes,
      contentType: 'application/octet-stream',
    );
  }

  Future<String> _uploadBytes({
    required String objectPath,
    required Uint8List bytes,
    required String contentType,
  }) async {
    try {
      await _client.storage.from(bucketName).uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: contentType,
            ),
          );
      try {
        // 1-year signed URL works on private `chat_media` bucket with CachedNetworkImage.
        return await _client.storage
            .from(bucketName)
            .createSignedUrl(objectPath, 31536000);
      } catch (_) {
        return _client.storage.from(bucketName).getPublicUrl(objectPath);
      }
    } on StorageException catch (e) {
      throw MediaUploadFailure(e.message);
    } catch (e) {
      throw MediaUploadFailure('Media upload failed: $e');
    }
  }
}

final mediaUploadServiceProvider = Provider<MediaUploadService>(
  (ref) => MediaUploadService(),
);

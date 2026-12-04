import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Pinch-to-zoom fullscreen image viewer supporting both local previews and HTTPS URLs.
class FullscreenImageViewer extends StatelessWidget {
  const FullscreenImageViewer({
    super.key,
    this.mediaUrl,
    this.localPath,
    this.caption,
  });

  final String? mediaUrl;
  final String? localPath;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    Widget imageWidget;
    if (mediaUrl != null && mediaUrl!.isNotEmpty) {
      imageWidget = CachedNetworkImage(
        imageUrl: mediaUrl!,
        fit: BoxFit.contain,
        placeholder: (_, _) => const CircularProgressIndicator(),
        errorWidget: (_, _, _) => const Icon(
          Icons.broken_image_outlined,
          color: Colors.white70,
          size: 48,
        ),
      );
    } else if (!kIsWeb && localPath != null && localPath!.isNotEmpty) {
      imageWidget = Image.file(File(localPath!), fit: BoxFit.contain);
    } else {
      imageWidget = const Icon(
        Icons.image_not_supported_outlined,
        color: Colors.white70,
        size: 48,
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: caption != null && caption!.isNotEmpty
            ? Text(caption!, maxLines: 1, overflow: TextOverflow.ellipsis)
            : const Text('Photo'),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4.5,
          child: imageWidget,
        ),
      ),
    );
  }
}

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/platform_capabilities.dart';

/// Attachment callbacks triggered from [showAttachmentSheet].
class AttachmentCallbacks {
  const AttachmentCallbacks({
    required this.onImagePicked,
    required this.onFilePicked,
    required this.onLocationPicked,
    required this.onContactPicked,
    required this.onError,
  });

  final Future<void> Function(Uint8List bytes, String? localPath) onImagePicked;
  final Future<void> Function(
    Uint8List bytes,
    String fileName,
    int? size,
    String? localPath,
  ) onFilePicked;
  final Future<void> Function(double lat, double lng, String label)
      onLocationPicked;
  final Future<void> Function(String name, String phone) onContactPicked;
  final void Function(String message) onError;
}

/// Shows the WhatsApp-style attachment picker sheet (Gallery, Camera, Document,
/// Location, Contact).
Future<void> showAttachmentSheet(
  BuildContext context, {
  required AttachmentCallbacks callbacks,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Wrap(
            spacing: 24,
            runSpacing: 20,
            alignment: WrapAlignment.spaceEvenly,
            children: [
              _AttachmentTile(
                icon: Icons.photo_library_rounded,
                label: 'Gallery',
                color: AppColors.indigo,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _pickImage(ImageSource.gallery, callbacks);
                },
              ),
              if (PlatformCapabilities.supportsCameraCapture)
                _AttachmentTile(
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  color: AppColors.rose,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _pickImage(ImageSource.camera, callbacks);
                  },
                ),
              _AttachmentTile(
                icon: Icons.insert_drive_file_rounded,
                label: 'Document',
                color: AppColors.cyan,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _pickDocument(callbacks);
                },
              ),
              _AttachmentTile(
                icon: Icons.location_on_rounded,
                label: 'Location',
                color: AppColors.emerald,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _pickLocation(callbacks);
                },
              ),
              _AttachmentTile(
                icon: Icons.person_pin_rounded,
                label: 'Contact',
                color: Colors.amber,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _pickContact(context, callbacks);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _pickImage(ImageSource source, AttachmentCallbacks cb) async {
  try {
    final picked = await ImagePicker().pickImage(source: source);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    await cb.onImagePicked(bytes, picked.path);
  } catch (e) {
    cb.onError('Could not pick image: $e');
  }
}

Future<void> _pickDocument(AttachmentCallbacks cb) async {
  try {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.xFile.readAsBytes();
    await cb.onFilePicked(bytes, file.name, file.lengthSync(), file.path);
  } catch (e) {
    cb.onError('Could not pick document: $e');
  }
}

Future<void> _pickLocation(AttachmentCallbacks cb) async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      cb.onError('Location permission denied.');
      return;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    var label = 'Shared Location';
    try {
      final places = await Geocoding().placemarkFromCoordinates(
        pos.latitude,
        pos.longitude,
      );
      if (places.isNotEmpty) {
        final place = places.first;
        final parts = [place.locality, place.administrativeArea, place.country]
            .whereType<String>()
            .where((p) => p.isNotEmpty)
            .toList();
        if (parts.isNotEmpty) label = parts.join(', ');
      }
    } catch (_) {}
    await cb.onLocationPicked(pos.latitude, pos.longitude, label);
  } catch (e) {
    cb.onError('Unable to fetch location: $e');
  }
}

Future<void> _pickContact(
  BuildContext hostContext,
  AttachmentCallbacks cb,
) async {
  if (!PlatformCapabilities.supportsNativeContactPicker) {
    await _promptManualContact(hostContext, cb);
    return;
  }
  try {
    final status = await FlutterContacts.permissions.request(PermissionType.read);
    if (status != PermissionStatus.granted &&
        status != PermissionStatus.limited) {
      cb.onError('Contacts permission denied.');
      return;
    }
    final contact = await FlutterContacts.native.showPicker(
      properties: {ContactProperty.name, ContactProperty.phone},
    );
    if (contact == null) return;
    final name = (contact.displayName ?? '').trim().isNotEmpty
        ? contact.displayName!.trim()
        : 'Shared Contact';
    final phone =
        contact.phones.isNotEmpty ? contact.phones.first.number : 'No number';
    await cb.onContactPicked(name, phone);
  } catch (e) {
    cb.onError('Unable to share contact: $e');
  }
}

Future<void> _promptManualContact(
  BuildContext context,
  AttachmentCallbacks cb,
) async {
  if (!context.mounted) return;
  final nameCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (dlgCtx) => AlertDialog(
      title: const Text('Share Contact'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone Number'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dlgCtx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = nameCtrl.text.trim();
            final phone = phoneCtrl.text.trim();
            if (name.isEmpty || phone.isEmpty) return;
            Navigator.of(dlgCtx).pop((name, phone));
          },
          child: const Text('Share'),
        ),
      ],
    ),
  );
  nameCtrl.dispose();
  phoneCtrl.dispose();
  if (result != null) {
    await cb.onContactPicked(result.$1, result.$2);
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 78,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: color.withValues(alpha: 0.18),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 8),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}

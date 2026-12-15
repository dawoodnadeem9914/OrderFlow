import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils.dart';

/// An image the user picked, already checked and ready to upload.
class PickedImage {
  final Uint8List bytes;
  final String extension; // jpg, png or webp
  final String contentType; // image/jpeg, image/png or image/webp

  const PickedImage(this.bytes, this.extension, this.contentType);
}

/// Picking, checking, uploading and deleting images in Supabase Storage.
///
/// Limits are checked here first (for a clear message) AND by Supabase
/// Storage itself (bucket limit 2 MB, JPG/PNG/WebP only, own folder only),
/// so a modified app still cannot upload anything else.
class ImageService {
  static const bucket = 'orderflow-images';
  static const maxBytes = 2 * 1024 * 1024; // 2 MB

  static SupabaseClient get _c => Supabase.instance.client;

  /// Opens the gallery, shrinks the photo, and checks size and type.
  /// Returns null if the user cancelled or the image is not allowed
  /// (a message is shown in that case).
  static Future<PickedImage?> pick(
    BuildContext context, {
    double maxSize = 1200,
  }) async {
    final XFile? file;

    try {
      // Resizing + quality 80 keeps most photos well under 2 MB.
      file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: maxSize,
        maxHeight: maxSize,
        imageQuality: 80,
      );
    } catch (e) {
      if (context.mounted) toast(context, 'Could not open images: $e');
      return null;
    }

    if (file == null) return null; // cancelled

    final bytes = await file.readAsBytes();

    if (!context.mounted) return null;

    final type = _detectType(bytes);

    if (type == null) {
      toast(context, 'Only JPG, PNG or WebP images are allowed.');
      return null;
    }

    if (bytes.length > maxBytes) {
      final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      toast(
        context,
        'This image is $mb MB. The maximum is 2 MB - '
        'please choose a smaller image.',
      );
      return null;
    }

    return PickedImage(bytes, type.$1, type.$2);
  }

  /// Looks at the first bytes of the file (not just the file name)
  /// to find the real image type.
  static (String, String)? _detectType(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return ('jpg', 'image/jpeg');
    }
    if (b.length >= 8 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47) {
      return ('png', 'image/png');
    }
    if (b.length >= 12 &&
        b[0] == 0x52 && // R
        b[1] == 0x49 && // I
        b[2] == 0x46 && // F
        b[3] == 0x46 && // F
        b[8] == 0x57 && // W
        b[9] == 0x45 && // E
        b[10] == 0x42 && // B
        b[11] == 0x50) {
      // P
      return ('webp', 'image/webp');
    }
    return null;
  }

  /// Uploads into the signed-in user's own folder and returns the
  /// storage path, e.g. "<user id>/products/1734250000000_123456.jpg".
  /// [folder] must be 'products', 'logo' or 'avatar'.
  static Future<String> upload(String folder, PickedImage image) async {
    final userId = _c.auth.currentUser?.id;
    if (userId == null) throw Exception('Please sign in first.');

    final unique =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(999999)}';
    final path = '$userId/$folder/$unique.${image.extension}';

    await _c.storage.from(bucket).uploadBinary(
          path,
          image.bytes,
          fileOptions: FileOptions(
            contentType: image.contentType,
            upsert: false,
          ),
        );

    return path;
  }

  /// Deletes an old image. Never throws: a missing file is not a problem.
  static Future<void> delete(String? path) async {
    if (path == null || path.isEmpty) return;

    try {
      await _c.storage.from(bucket).remove([path]);
    } catch (_) {
      // Ignore: the record is already updated; the file may be gone.
    }
  }

  /// Public web address of an image, or null if there is no image.
  static String? url(String? path) {
    if (path == null || path.isEmpty) return null;
    return _c.storage.from(bucket).getPublicUrl(path);
  }
}

/// Shows a stored image, or a placeholder icon if there is none
/// (or it fails to load).
class StoredImage extends StatelessWidget {
  final String? path;
  final double? width;
  final double? height;
  final double radius;
  final IconData placeholderIcon;
  final BoxFit fit;

  const StoredImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.radius = 12,
    this.placeholderIcon = Icons.image_outlined,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    final url = ImageService.url(path);

    final placeholder = Container(
      width: width,
      height: height,
      color: const Color(0xFFE6F6F2),
      alignment: Alignment.center,
      child: Icon(placeholderIcon, color: const Color(0xFF0F9D8A)),
    );

    if (url == null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: placeholder,
      );
    }

    final image = Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => placeholder,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          width: width,
          height: height,
          color: const Color(0xFFF1F4F8),
          alignment: Alignment.center,
          child: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      // White behind the photo so "contain" images look clean.
      child: Container(
        width: width,
        height: height,
        color: Colors.white,
        child: image,
      ),
    );
  }
}

/// Opens a large preview of a stored image (tap outside or Close).
Future<void> showImagePreview(
  BuildContext context, {
  required String? path,
  required String title,
  List<Widget> actions = const [],
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              AspectRatio(
                aspectRatio: 1,
                child: StoredImage(
                  path: path,
                  fit: BoxFit.contain,
                  radius: 16,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  ...actions,
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

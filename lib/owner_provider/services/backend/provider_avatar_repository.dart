import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Decode real pixels; square crop and re-encode without source EXIF/GPS data.
Uint8List prepareProviderAvatar(Uint8List source) {
  if (source.isEmpty || source.length > 5 * 1024 * 1024) {
    throw const FormatException('Choose a photo up to 5 MB.');
  }
  final decoder = img.findDecoderForData(source);
  final info = decoder?.startDecode(source);
  if (info == null ||
      info.width * info.height > 24000000 ||
      info.width > 12000 ||
      info.height > 12000 ||
      info.numFrames != 1) {
    throw const FormatException(
      'Choose a still JPG, PNG or WebP photo up to 24 megapixels.',
    );
  }
  if (decoder is! img.JpegDecoder &&
      decoder is! img.PngDecoder &&
      decoder is! img.WebPDecoder) {
    throw const FormatException('Choose a JPG, PNG or WebP photo.');
  }
  final image = decoder!.decodeFrame(0);
  if (image == null)
    throw const FormatException(
      'This photo could not be read. Choose another.',
    );
  final oriented = img.bakeOrientation(image);
  // Crop first: resizing an extreme panorama to a square's minimum edge can
  // otherwise allocate an enormous intermediate bitmap.
  final side = min(oriented.width, oriented.height);
  final square = img.copyCrop(
    oriented,
    x: (oriented.width - side) ~/ 2,
    y: (oriented.height - side) ~/ 2,
    width: side,
    height: side,
  );
  final crop = img.copyResize(square, width: 512, height: 512);
  final clean = img.Image(width: 512, height: 512, numChannels: 3);
  img.fill(clean, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(clean, crop);
  final result = img.encodeJpg(clean, quality: 85);
  if (result.length > 1048576)
    throw const FormatException('Choose a smaller photo.');
  return result;
}

class ProviderAvatarUploadException implements Exception {
  const ProviderAvatarUploadException();
}

class ProviderAvatarRepository {
  const ProviderAvatarRepository(this.client);
  final SupabaseClient client;
  static const bucket = 'provider-avatars';

  Future<String> upload(Uint8List bytes, String actor) async {
    if (client.auth.currentUser?.id != actor ||
        bytes.isEmpty ||
        bytes.length > 1048576) {
      throw StateError('Check your account and photo before saving.');
    }
    final random = Random.secure();
    final token = List.generate(16, (_) => random.nextInt(256));
    token[6] = (token[6] & 15) | 64;
    token[8] = (token[8] & 63) | 128;
    final hex = token.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    final path = '$actor/$id.jpg';
    await client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
    if (client.auth.currentUser?.id != actor)
      throw StateError('Session changed.');
    return path;
  }

  Future<String?> signedUrl(String? path) async {
    if (path == null) return null;
    try {
      return await client.storage.from(bucket).createSignedUrl(path, 600);
    } catch (_) {
      return null;
    }
  }

  Future<void> removeUnused(String path, String actor) async {
    if (client.auth.currentUser?.id != actor || !path.startsWith('$actor/'))
      return;
    try {
      await client.storage.from(bucket).remove([path]);
    } catch (_) {
      /* Saved references are protected by RLS. */
    }
  }

  Future<Map<String, dynamic>> presentation(String providerId) async {
    final actor = client.auth.currentUser?.id;
    final raw = await client.rpc(
      'provider_avatar_metadata',
      params: {'p_provider_id': providerId},
    );
    if (client.auth.currentUser?.id != actor || raw == null) return {};
    final row = Map<String, dynamic>.from(raw as Map);
    row['avatar_url'] = await signedUrl(row['avatar_path'] as String?);
    if (client.auth.currentUser?.id != actor) return {};
    return row;
  }
}

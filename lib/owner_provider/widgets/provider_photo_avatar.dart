import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../theme/app_theme.dart';

class ProviderPhotoAvatar extends StatelessWidget {
  const ProviderPhotoAvatar({
    super.key,
    required this.name,
    this.colourIndex = 0,
    this.url,
    this.bytes,
    this.size = 48,
  });
  final String name;
  final int colourIndex;
  final String? url;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: const [
        AppColors.primary,
        AppColors.secondary,
        Color(0xff6366f1),
        Color(0xfffb8c00),
        Color(0xffef4444),
        Color(0xff8b5cf6),
      ][colourIndex.clamp(0, 5)],
      child: Center(
        child: Text(
          name.trim().isEmpty
              ? '?'
              : String.fromCharCode(name.trim().runes.first).toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontSize: size * .4,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    return Semantics(
      label: 'Provider profile photo',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipOval(
          child: bytes != null
              ? Image.memory(
                  bytes!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                )
              : url != null
              ? Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                )
              : fallback,
        ),
      ),
    );
  }
}

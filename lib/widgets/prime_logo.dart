import 'package:flutter/material.dart';

class PrimeLogo extends StatelessWidget {
  final double size;
  final bool showBorder;
  final double borderRadius;

  const PrimeLogo({
    super.key,
    this.size = 44,
    this.showBorder = true,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: showBorder
            ? Border.all(color: const Color(0xFFD4AF37), width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          showBorder ? (borderRadius - 1.5).clamp(0, 100) : borderRadius,
        ),
        child: Image.asset(
          'assets/images/prime_estate_logo.jpg',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: const Color(0xFF0F2254),
            alignment: Alignment.center,
            child: Icon(
              Icons.apartment_rounded,
              color: const Color(0xFFD4AF37),
              size: size * 0.55,
            ),
          ),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';

/// "Nexus-WhatsApp Glass" design system color tokens for EC Communication V2.
abstract final class AppColors {
  // Dark Obsidian Palette
  static const Color darkBackground = Color(0xFF0B0D17);
  static const Color darkSurface = Color(0xFF131629);
  static const Color darkCard = Color(0xFF1B1F38);
  static const Color darkBorder = Color(0xFF262B4D);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkTextMuted = Color(0xFF64748B);
  static const Color darkGlassSurface = Color(0xCC131629);
  static const Color darkGlassCard = Color(0xB31B1F38);

  // Brand & Semantic Accents
  static const Color indigo = Color(0xFF6366F1);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color emerald = Color(0xFF10B981);
  static const Color rose = Color(0xFFFB7185);

  // Light Theme Palette
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextMuted = Color(0xFF94A3B8);
  static const Color lightGlassSurface = Color(0xCCFFFFFF);

  // Brand Gradient
  static const LinearGradient brandGradient = LinearGradient(
    colors: [indigo, cyan],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF0B0D12);
  static const panel = Color(0xFF151923);
  static const accent = Color(0xFF8B5CF6);
  static const cyan = Color(0xFF22D3EE);
  static const muted = Color(0xFF9CA3AF);
  static const danger = Color(0xFFF87171);
  static const ok = Color(0xFF34D399);
}

ThemeData buildTheme() => ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.accent,
        secondary: AppColors.cyan,
        surface: AppColors.panel,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    );

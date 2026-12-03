import 'package:flutter/material.dart';

/// Exact color and shape tokens from the approved design (`:root` block, `--a-*`).
abstract final class BasmaColors {
  static const ink = Color(0xFF1C1E5E); // --a-ink: hero "ink" surfaces
  static const ink2 = Color(0xFFCFD1FF); // --a-ink-2: text on primary container
  static const primary = Color(0xFF8689FF); // --a-primary
  static const onPrimary = Color(0xFF0B0C24); // --a-on-primary
  static const primaryContainer = Color(0xFF2A2D75); // --a-primary-c
  static const bg = Color(0xFF0C0D26); // --a-bg
  static const surface = Color(0xFF171939); // --a-surface
  static const on = Color(0xFFECEEFB); // --a-on
  static const mute = Color(0xFFA4A7C8); // --a-mute
  static const outline = Color(0xFF2A2D5C); // --a-outline
  static const success = Color(0xFF4FE0A3);
  static const successContainer = Color(0xFF10382D);
  static const warning = Color(0xFFFFC266);
  static const warningContainer = Color(0xFF3B2B0B);
  static const error = Color(0xFFFF8F86);
  static const errorContainer = Color(0xFF44181B);
  static const ridge = Color(0xFF8F93FF);
  static const switchOff = Color(0xFF3A3D70);
  static const dashed = Color(0xFF5A5D92);
  static const glass = Color(0x1FFFFFFF); // rgba(255,255,255,.12)
}

abstract final class BasmaRadius {
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
}

const kFont = 'Cairo';

/// Latin, tabular figures for percentages and IDs (design rule).
const kTabular = [FontFeature.tabularFigures()];

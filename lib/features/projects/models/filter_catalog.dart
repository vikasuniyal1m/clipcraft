// Filter catalog for the Filter Browser with reusable filter data model.

import 'package:flutter/material.dart';

/// Filter parameters for color grading.
class FilterParameters {
  const FilterParameters({
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.warmth = 0,
    this.tint = 0,
    this.fade = 0,
  });

  final double brightness;
  final double contrast;
  final double saturation;
  final double warmth;
  final double tint;
  final double fade;

  FilterParameters copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? warmth,
    double? tint,
    double? fade,
  }) {
    return FilterParameters(
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      warmth: warmth ?? this.warmth,
      tint: tint ?? this.tint,
      fade: fade ?? this.fade,
    );
  }
}

/// Reusable filter data model for the Filter Browser.
class FilterSpec {
  const FilterSpec({
    required this.id,
    required this.name,
    required this.thumbnail,
    this.defaultIntensity = 1.0,
    required this.parameters,
  });

  final String id;
  final String name;
  final Color thumbnail;
  final double defaultIntensity;
  final FilterParameters parameters;
}

/// Static filter catalog with curated filters.
///
/// Preset matrices are built from [FilterParameters] via
/// [PreviewLook.filterMatrix] / [PreviewLook.matrixFromParameters].
abstract final class FilterCatalog {
  static const filters = <FilterSpec>[
    FilterSpec(
      id: 'original',
      name: 'Original',
      thumbnail: Color(0xFF9CA3AF),
      defaultIntensity: 1.0,
      parameters: FilterParameters(),
    ),
    FilterSpec(
      id: 'cinematic',
      name: 'Cinematic',
      thumbnail: Color(0xFF1E3A8A),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: -0.1,
        contrast: 0.2,
        saturation: -0.1,
        warmth: -0.2,
        tint: 0.05,
      ),
    ),
    FilterSpec(
      id: 'vintage',
      name: 'Vintage',
      thumbnail: Color(0xFFB45309),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: 0.1,
        contrast: -0.1,
        saturation: -0.2,
        warmth: 0.3,
        tint: 0.1,
        fade: 0.15,
      ),
    ),
    FilterSpec(
      id: 'warm',
      name: 'Warm',
      thumbnail: Color(0xFFF59E0B),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: 0.05,
        contrast: 0.1,
        saturation: 0.1,
        warmth: 0.4,
        tint: 0.05,
      ),
    ),
    FilterSpec(
      id: 'cool',
      name: 'Cool',
      thumbnail: Color(0xFF3B82F6),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: -0.05,
        contrast: 0.1,
        saturation: -0.1,
        warmth: -0.4,
        tint: -0.05,
      ),
    ),
    FilterSpec(
      id: 'bright',
      name: 'Bright',
      thumbnail: Color(0xFFFBBF24),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: 0.3,
        contrast: 0.1,
        saturation: 0.15,
        warmth: 0.1,
      ),
    ),
    FilterSpec(
      id: 'dramatic',
      name: 'Dramatic',
      thumbnail: Color(0xFF4B5563),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: -0.2,
        contrast: 0.4,
        saturation: -0.3,
        warmth: -0.1,
      ),
    ),
    FilterSpec(
      id: 'retro',
      name: 'Retro',
      thumbnail: Color(0xFFEC4899),
      defaultIntensity: 1.0,
      parameters: FilterParameters(
        brightness: 0.15,
        contrast: -0.05,
        saturation: 0.2,
        warmth: 0.2,
        tint: 0.1,
        fade: 0.1,
      ),
    ),
    FilterSpec(
      id: 'bw',
      name: 'Black & White',
      thumbnail: Color(0xFF1F2937),
      defaultIntensity: 1.0,
      // saturation −1 signals greyscale; brightness/contrast still applied.
      parameters: FilterParameters(
        brightness: 0.1,
        contrast: 0.2,
        saturation: -1.0,
      ),
    ),
  ];

  /// Get filter by ID.
  static FilterSpec? getById(String id) {
    for (final filter in filters) {
      if (filter.id == id) return filter;
    }
    return null;
  }

  /// Get filter by name.
  static FilterSpec? getByName(String name) {
    for (final filter in filters) {
      if (filter.name == name) return filter;
    }
    return null;
  }

  /// Get filter ID from preset name.
  static String? getIdFromPreset(String preset) {
    final filter = getByName(preset);
    return filter?.id;
  }

  /// Display / matrix preset name for a catalog [id].
  static String presetNameForId(String id) {
    return getById(id)?.name ?? 'Original';
  }
}

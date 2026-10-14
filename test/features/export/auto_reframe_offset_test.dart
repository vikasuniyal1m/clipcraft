// Numeric sanity checks for computeAutoReframeOffsetX — pure arithmetic,
// no Flutter binding needed. Verifies direction and rough magnitude since
// this formula was hand-derived as the inverse of an existing ffmpeg
// filter-chain expression, not copied from a known-working example.

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_starter_kit/features/export/utils/clip_crop_export_mapper.dart';

void main() {
  // 1920x1080 (16:9) source, cropping to 9:16 (0.5625) at zoom 1.3 — the
  // same shape of numbers autoReframeClip() actually uses.
  const sourceW = 1920.0;
  const sourceH = 1080.0;
  const aspect = 9 / 16;
  const zoom = 1.3;

  test('face exactly centered -> ~zero offset', () {
    final offset = computeAutoReframeOffsetX(
      faceCenterXPx: sourceW / 2,
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: aspect,
      zoom: zoom,
    );
    expect(offset.abs(), lessThan(0.05));
  });

  test('face left of center -> negative offset (pans crop left)', () {
    final offset = computeAutoReframeOffsetX(
      faceCenterXPx: sourceW * 0.3,
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: aspect,
      zoom: zoom,
    );
    expect(offset, lessThan(0));
  });

  test('face right of center -> positive offset (pans crop right)', () {
    final offset = computeAutoReframeOffsetX(
      faceCenterXPx: sourceW * 0.7,
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: aspect,
      zoom: zoom,
    );
    expect(offset, greaterThan(0));
  });

  test('offset is symmetric for mirrored face positions', () {
    final left = computeAutoReframeOffsetX(
      faceCenterXPx: sourceW * 0.25,
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: aspect,
      zoom: zoom,
    );
    final right = computeAutoReframeOffsetX(
      faceCenterXPx: sourceW * 0.75,
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: aspect,
      zoom: zoom,
    );
    expect(left, closeTo(-right, 0.01));
  });

  test('an extreme off-center face clamps instead of blowing up', () {
    final offset = computeAutoReframeOffsetX(
      faceCenterXPx: 1, // essentially the far left edge
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: aspect,
      zoom: zoom,
    );
    // Should still be a finite, bounded pan, not an enormous or NaN value.
    expect(offset.isFinite, isTrue);
    expect(offset.abs(), lessThan(10));
  });

  test('null/invalid aspect ratio is a safe no-op', () {
    final offset = computeAutoReframeOffsetX(
      faceCenterXPx: sourceW * 0.1,
      originalWidth: sourceW,
      originalHeight: sourceH,
      aspectRatio: null,
      zoom: zoom,
    );
    expect(offset, 0);
  });
}

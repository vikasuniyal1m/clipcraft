import 'package:flutter_starter_kit/core/ai/ask_ai_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeAskAiAction', () {
    test('accepts canonical and messy ids', () {
      expect(normalizeAskAiAction('autoCaption'), 'autoCaption');
      expect(normalizeAskAiAction('auto_caption'), 'autoCaption');
      expect(normalizeAskAiAction('Auto Caption'), 'autoCaption');
      expect(normalizeAskAiAction('remove silence'), 'aiCut');
      expect(normalizeAskAiAction('unknown'), 'unknown');
      expect(normalizeAskAiAction('nope'), isNull);
    });
  });

  group('routeAskAiByKeywords', () {
    test('maps common phrases', () {
      expect(routeAskAiByKeywords('add captions')?.action, 'autoCaption');
      expect(routeAskAiByKeywords('please remove silence')?.action, 'aiCut');
      expect(routeAskAiByKeywords('split on beats')?.action, 'beatSync');
      expect(routeAskAiByKeywords('instagram hashtags')?.action, 'sharePack');
      expect(routeAskAiByKeywords('hello world'), isNull);
    });
  });

  group('resolveAskAiRoute', () {
    test('prefers model when valid', () {
      final r = resolveAskAiRoute(
        userMessage: 'whatever',
        modelAction: 'beat_sync',
        modelDetail: 'beats',
      );
      expect(r.action, 'beatSync');
      expect(r.fromKeywords, isFalse);
    });

    test('falls back to keywords when model unknown', () {
      final r = resolveAskAiRoute(
        userMessage: 'add captions please',
        modelAction: 'unknown',
        modelDetail: '',
      );
      expect(r.action, 'autoCaption');
      expect(r.fromKeywords, isTrue);
    });
  });
}

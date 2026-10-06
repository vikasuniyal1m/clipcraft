// Riverpod state for the single active AI Blend editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ai_blend_project.dart';

final aiBlendProvider = NotifierProvider<AiBlendNotifier, AiBlendProject?>(
  AiBlendNotifier.new,
);

class AiBlendNotifier extends Notifier<AiBlendProject?> {
  @override
  AiBlendProject? build() => null;

  void start() {
    state = AiBlendProject.empty();
  }

  void clear() {
    state = null;
  }

  void setImageAt(int index, String path) {
    final current = state ?? AiBlendProject.empty();
    state = current.withImageAt(index, path);
  }

  void setDirection(BlendDirection value) {
    final current = state;
    if (current == null) return;
    state = current.withDirection(value);
  }

  void setFeather(double value) {
    final current = state;
    if (current == null) return;
    state = current.withFeather(value);
  }
}

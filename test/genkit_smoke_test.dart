import 'package:flutter_test/flutter_test.dart';

/// Live Genkit calls stack-overflow inside `flutter_test` isolates
/// (Genkit INTERNAL / Stack Overflow). Device/simulator works — verified with
/// `flutter run -t lib/genkit_smoke_main.dart` on iOS.
void main() {
  test(
    'Genkit live smoke is device-only',
    () {},
    skip: 'Use lib/genkit_smoke_main.dart on a simulator/device; '
        'flutter_test isolates break genkit_google_genai HTTP.',
  );
}

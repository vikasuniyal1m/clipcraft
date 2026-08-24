import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_starter_kit/core/api/api_result.dart';

void main() {
  test('Success and Failure Result variants', () {
    const success = Success<int>(42);
    const failure = Failure<int>(message: 'oops', code: 'ERR');

    expect(success.data, 42);
    expect(failure.message, 'oops');
    expect(failure.code, 'ERR');
  });

  test('FailureException carries message and code', () {
    const err = FailureException(message: 'broken', code: 'X');
    expect(err.message, 'broken');
    expect(err.code, 'X');
    expect(err.toFailure<void>().message, 'broken');
  });
}

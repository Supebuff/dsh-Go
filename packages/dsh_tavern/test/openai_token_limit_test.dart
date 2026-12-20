import 'dart:convert';

import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const openai = 'https://api.openai.com/v1';
const mini = 'gpt-5.4-mini';
const luna = 'gpt-6-luna';

Future<Map<String, dynamic>> sentBody(
  String url,
  String model,
  Map<String, Object?> body, {
  bool prepared = false,
}) async {
  late Map<String, dynamic> posted;
  final client = TavernModelClient(
    clientFactory: () => MockClient((request) async {
      expect(request.method, 'POST');
      posted = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        '{"choices":[{"message":{"content":"hello"},"finish_reason":"stop"}]}',
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
  final cancellation = ModelCancellation();
  await client
      .generate(
        config: TavernModelConfig(baseUrl: url, model: model, deepseek: false, apiKey: () async => 'test-only'),
        body: body,
        cancellation: prepared
            ? ModelRequestContext(
                cancellation: cancellation,
                onUsageReport: (_) {},
                preparedBody: true,
                endpointOverride: Uri.parse('$url/chat/completions'),
              )
            : cancellation,
      )
      .toList();
  return posted;
}

void main() {
  for (final prepared in [false, true]) {
    test('OpenAI mini migrates the token limit (prepared=$prepared)', () async {
      final body = <String, Object?>{'model': mini, 'stream': false, 'max_tokens': 300, 'temperature': 1};
      final posted = await sentBody(openai, mini, body, prepared: prepared);
      expect(posted['max_completion_tokens'], 300);
      expect(posted.containsKey('max_tokens'), isFalse);
      expect(posted['temperature'], 1);
      expect(body['max_tokens'], 300);
      expect(body.containsKey('max_completion_tokens'), isFalse);
    });
  }
  for (final prepared in [false, true]) {
    test('OpenAI Luna migrates the token limit (prepared=$prepared)', () async {
      final body = <String, Object?>{'model': luna, 'stream': false, 'max_tokens': 300, 'temperature': 1};
      final posted = await sentBody(openai, luna, body, prepared: prepared);
      expect(posted['max_completion_tokens'], 300);
      expect(posted.containsKey('max_tokens'), isFalse);
      expect(posted['temperature'], 1);
      expect(body['max_tokens'], 300);
    });
  }

  test('OpenAI mini keeps an explicitly supplied new limit', () async {
    final posted = await sentBody(openai, mini, {'stream': false, 'max_tokens': 300, 'max_completion_tokens': 512});
    expect(posted['max_completion_tokens'], 512);
    expect(posted.containsKey('max_tokens'), isFalse);
  });
  test('custom providers and other OpenAI models retain max_tokens', () async {
    for (final target in [
      ('https://example.test/v1', mini),
      ('https://example.test/v1', luna),
      (openai, 'gpt-4.1-mini'),
      (openai, 'gpt-6-luna-preview'),
    ]) {
      final posted = await sentBody(target.$1, target.$2, {'stream': false, 'max_tokens': 300});
      expect(posted['max_tokens'], 300);
      expect(posted.containsKey('max_completion_tokens'), isFalse);
    }
  });
}

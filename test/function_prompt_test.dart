import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';
import 'package:project_vortexq8/services/function_calls.dart';
import 'package:project_vortexq8/services/function_prompt.dart';

/// A short template in the style of Qwen.
const _template = '''
{{- bos_token }}
{%- if tools %}[tools]
{%- for tool in tools %}{{ tool | tojson }}{% endfor %}
{%- endif %}
{%- for message in messages %}[{{ message.role }}]{{ message.content }}
{%- for call in message.tool_calls or [] %}<tool_call>{"name": "{{ call.function.name }}", "arguments": {{ call.function.arguments | tojson }}}</tool_call>
{%- endfor %}
{%- if message.role == 'tool' %} for {{ message.tool_call_id }}{% endif %}
{%- endfor %}
{%- if add_generation_prompt %}[assistant]{% endif %}''';

const _tools = [
  FunctionTool('read', description: 'Reads a file'),
  FunctionTool('list'),
];

LlamaChatMessage _say(LlamaChatRole role, String text) =>
    LlamaChatMessage.fromText(role: role, text: text);

final _talk = [
  _say(LlamaChatRole.system, 'Be brief.'),
  _say(LlamaChatRole.user, 'What is in a?'),
  const LlamaChatMessage.withContent(
    role: LlamaChatRole.assistant,
    content: [
      LlamaTextContent('Let me look.'),
      LlamaToolCallContent(
        id: 'x1',
        name: 'read',
        arguments: {'path': 'a'},
        rawJson: '{"path": "a"}',
      ),
    ],
  ),
  const LlamaChatMessage.withContent(
    role: LlamaChatRole.tool,
    content: [LlamaToolResultContent(id: 'x1', name: 'read', result: 'Hello')],
  ),
];

void main() {
  test('uses the template of the model', () {
    final prompt = functionPrompt(
      _template,
      messages: _talk,
      tools: _tools,
      bosToken: '<s>',
    )!;
    expect(prompt, startsWith('<s>[tools]{"type": "function"'));
    expect(prompt, contains('Reads a file'));
    expect(
      prompt,
      endsWith(
        '[system]Be brief.[user]What is in a?[assistant]Let me look.'
        '<tool_call>{"name": "read", "arguments": {"path": "a"}}</tool_call>'
        '[tool]Hello for x1[assistant]',
      ),
    );
    // Earlier calls stay readable when the next answer may not call.
    expect(
      functionPrompt(_template, messages: _talk, tools: const []),
      allOf(isNot(contains('[tools]')), contains('Hello for x1')),
    );
  });

  test('ends thoughts that a template starts', () {
    final prompt = functionPrompt(
      '$_template\n<think>\n',
      messages: _talk,
      tools: _tools,
    );
    expect(prompt, endsWith('[assistant]<think></think>\n'));
  });

  test('leaves it to an explanation when a template does not help', () {
    String? prompt(String template) =>
        functionPrompt(template, messages: _talk, tools: _tools);

    expect(prompt('{{ messages[0].content }}'), isNull);
    // It has no place for the functions.
    expect(
      prompt('{# tools tool_calls <tool_call> #}{{ messages[0].content }}'),
      isNull,
    );
    // It refuses this talk.
    expect(prompt("$_template{{ raise_exception('No') }}"), isNull);
    // Its model writes calls in a way that nobody here can read.
    expect(prompt(_template.replaceAll('tool_call>', 'x>')), isNull);
  });

  test('explains functions to other models', () {
    final messages = explainFunctions(_talk, _tools);
    expect(
      [for (final message in messages) message.role],
      [
        LlamaChatRole.system,
        LlamaChatRole.user,
        LlamaChatRole.assistant,
        LlamaChatRole.user,
      ],
    );
    expect(messages.first.content, startsWith('Be brief.\n\n# Tools'));
    expect(messages.first.content, contains('"description":"Reads a file"'));
    expect(
      messages[2].content,
      'Let me look.\n<tool_call>\n{"name":"read","arguments":{"path":"a"}}\n'
      '</tool_call>',
    );
    expect(messages[3].content, '<tool_response>\nHello\n</tool_response>');

    // Its own words are what the reader understands.
    final reader = FunctionCallReader(_tools)..add(messages[2].content);
    expect(reader.calls.single.arguments, '{"path":"a"}');
  });

  test('lets the roles take turns', () {
    final messages = explainFunctions([
      ..._talk.skip(1),
      _talk.last,
      _say(LlamaChatRole.user, 'And now?'),
    ], _tools);
    expect(messages, hasLength(4));
    expect(messages.first.content, startsWith('# Tools'));
    expect(messages.last.content, endsWith('</tool_response>\n\nAnd now?'));

    expect(explainFunctions(_talk.sublist(1, 2), const []), hasLength(1));
  });

  test('starts a call in the way of the model', () {
    for (final (template, start) in [
      ('<|tool_call>call:', '<|tool_call>call:read{'),
      ('<tool_call>\n<function=', '<tool_call>\n<function=read>\n'),
      ('<tool_call>', '<tool_call>\n{"name": "read", "arguments": '),
      ('[TOOL_CALLS] [ARGS]', '[TOOL_CALLS]read[ARGS]'),
      ('[TOOL_CALLS]', '[TOOL_CALLS][{"name": "read", "arguments": '),
      ('"parameters": ', '{"name": "read", "parameters": '),
    ]) {
      expect(startOfCall(template, 'read'), start);
      expect(start, startsWith(startOfCall(template)));

      final end = start.endsWith('{') ? '}' : '{}';
      final reader = FunctionCallReader(_tools)..add('$start$end');
      reader.close();
      expect(reader.calls.single.name, 'read', reason: start);
    }
  });
}

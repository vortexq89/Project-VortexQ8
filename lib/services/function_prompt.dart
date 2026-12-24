import 'dart:convert';

import 'package:dinja/dinja.dart';
import 'package:llamadart/llamadart.dart';

import 'function_calls.dart';

/// Ways to write calls that [FunctionCallReader] knows.
final _knownStyle = RegExp(
  r'<tool_call>|<\|tool_call>|\[TOOL_CALLS\]|<\|python_tag\|>|"parameters": ',
);

/// Marks that the engine has to show in an answer. It hides some of them
/// otherwise, because they are single tokens with a special meaning.
const marksOfCalls = [
  '<tool_call>',
  '</tool_call>',
  '<|tool_call>',
  '<tool_call|>',
  '[TOOL_CALLS]',
  '[CALL_ID]',
  '[ARGS]',
  '<|python_tag|>',
];

/// Where an answer is over. The engine mostly knows, but some models write
/// these marks as plain text.
const endsOfAnswers = [
  '<|im_end|>',
  '<turn|>',
  '<|tool_response>',
  '<|eot_id|>',
  '<|eom_id|>',
];

/// Writes the prompt for an answer that may call [tools], using the chat
/// [template] that comes with the model.
///
/// Returns null when the template has no place for functions, or when nobody
/// here knows how the model writes a call. [explainFunctions] helps then.
String? functionPrompt(
  String template, {
  required List<LlamaChatMessage> messages,
  required List<FunctionTool> tools,
  String bosToken = '',
  String eosToken = '',
}) {
  if (!template.contains('tools') ||
      !template.contains('tool_calls') ||
      !_knownStyle.hasMatch(template)) {
    return null;
  }
  final String prompt;
  try {
    prompt = Template(template).render({
      'messages': [
        for (final message in messages)
          _forTemplate(message, isGemma: template.contains('<|tool_call>')),
      ],
      'tools': tools.isEmpty ? null : [for (final tool in tools) tool.toJson()],
      'add_generation_prompt': true,
      'enable_thinking': false,
      'bos_token': bosToken,
      'eos_token': eosToken,
    });
  } catch (_) {
    // For example, some templates allow no more than one call in a message.
    return null;
  }
  if (!tools.every((tool) => prompt.contains(tool.name))) return null;
  // Some models always think first, unless their thoughts are over already.
  return prompt.trimRight().endsWith('<think>') ? '$prompt</think>\n' : prompt;
}

Map<String, Object?> _forTemplate(
  LlamaChatMessage message, {
  required bool isGemma,
}) {
  final result = message.parts.whereType<LlamaToolResultContent>().firstOrNull;
  if (result != null) {
    return {
      'role': 'tool',
      'tool_call_id': result.id,
      'name': result.name,
      'content': '${result.result}',
    };
  }
  final calls = message.parts.whereType<LlamaToolCallContent>();
  return {
    'role': message.role.name,
    // The template of Gemma 4 would put this text after the results.
    'content': calls.isNotEmpty && isGemma ? '' : _textOf(message),
    if (calls.isNotEmpty)
      'tool_calls': [
        for (final call in calls)
          {
            'id': call.id,
            'type': 'function',
            'function': {'name': call.name, 'arguments': call.arguments},
          },
      ],
  };
}

String _textOf(LlamaChatMessage message) =>
    message.parts.whereType<LlamaTextContent>().map((part) => part.text).join();

/// How a model with this [template] starts a call. It has to go on with one
/// when its answer already starts like this. A [name] chooses the function.
String startOfCall(String template, [String? name]) {
  String named(String before, String after) =>
      name == null ? before : '$before$name$after';

  if (template.contains('<|tool_call>')) return named('<|tool_call>call:', '{');
  if (template.contains('<function=')) {
    return named('<tool_call>\n<function=', '>\n');
  }
  if (template.contains('<tool_call>')) {
    return named('<tool_call>\n{"name": "', '", "arguments": ');
  }
  if (template.contains('[ARGS]')) return named('[TOOL_CALLS]', '[ARGS]');
  if (template.contains('[TOOL_CALLS]')) {
    return named('[TOOL_CALLS][{"name": "', '", "arguments": ');
  }
  return named('{"name": "', '", "parameters": ');
}

/// Tells a model about [tools] in plain words, for one that did not learn to
/// call functions. Calls and results in [messages] become text.
List<LlamaChatMessage> explainFunctions(
  List<LlamaChatMessage> messages,
  List<FunctionTool> tools, {
  bool mustCall = false,
}) {
  final parts = <(LlamaChatRole, String)>[
    if (messages.firstOrNull?.role != LlamaChatRole.system)
      (LlamaChatRole.system, ''),
    for (final message in messages)
      if (message.role == LlamaChatRole.tool)
        // Few models know another role than these three.
        (LlamaChatRole.user, _resultAsText(message))
      else
        (message.role, _callsAsText(message)),
  ];
  if (tools.isNotEmpty) {
    parts[0] = (
      LlamaChatRole.system,
      '${parts[0].$2}\n\n${_explanation(tools, mustCall: mustCall)}'.trimLeft(),
    );
  }

  final joined = <(LlamaChatRole, String)>[];
  for (final (role, text) in parts) {
    if (text.isEmpty && role == LlamaChatRole.system) continue;
    // Many templates want the roles to take turns.
    if (joined.lastOrNull?.$1 == role) {
      joined.last = (role, '${joined.last.$2}\n\n$text');
    } else {
      joined.add((role, text));
    }
  }
  return [
    for (final (role, text) in joined)
      LlamaChatMessage.fromText(role: role, text: text),
  ];
}

String _explanation(List<FunctionTool> tools, {required bool mustCall}) =>
    '''
# Tools

You can call functions. This is the list, with one function on each line:
<tools>
${tools.map((tool) => jsonEncode(tool.toJson()['function'])).join('\n')}
</tools>

To call a function, write its name and arguments as JSON between these marks:
<tool_call>
{"name": "the name of the function", "arguments": {"an argument": "its value"}}
</tool_call>

Stop after the call. You get the result between <tool_response> and </tool_response>.
${mustCall ? 'Your next answer has to be a function call.' : 'When no function helps, answer without a call.'}''';

String _resultAsText(LlamaChatMessage message) => message.parts
    .whereType<LlamaToolResultContent>()
    .map((part) => '<tool_response>\n${part.result}\n</tool_response>')
    .join('\n');

String _callsAsText(LlamaChatMessage message) => [
  if (_textOf(message) case final text when text.isNotEmpty) text,
  for (final call in message.parts.whereType<LlamaToolCallContent>())
    '<tool_call>\n'
        '${jsonEncode({'name': call.name, 'arguments': call.arguments})}\n'
        '</tool_call>',
].join('\n');

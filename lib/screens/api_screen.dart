import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../services/llm_service.dart';
import '../services/local_api_server_service.dart';
import '../theme/app_theme.dart';
import '../widgets/code_block.dart';
import '../widgets/common.dart';

/// Lets other programs, such as code editors, use the loaded model.
class ApiScreen extends StatefulWidget {
  const ApiScreen({super.key});

  @override
  State<ApiScreen> createState() => _ApiScreenState();
}

class _ApiScreenState extends State<ApiScreen> {
  final _server = Get.find<LocalApiServerService>();
  final _llm = Get.find<LlmService>();
  late final _port = TextEditingController(text: '${_server.port.value}');

  bool _showKey = false;
  bool _isTesting = false;
  String? _testAnswer;
  bool _testFailed = false;
  String? _deviceIp;
  String _sample = 'Terminal';

  @override
  void initState() {
    super.initState();
    _server.getDeviceIp().then((ip) {
      if (mounted) setState(() => _deviceIp = ip);
    });
  }

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  /// The address that other programs use. Another device needs this device's
  /// own address in the network.
  String get _address {
    final host = _server.allInterfaces.value
        ? _deviceIp ?? '127.0.0.1'
        : '127.0.0.1';
    return 'http://$host:${_server.port.value}/v1';
  }

  Future<void> _savePort() async {
    final port = int.tryParse(_port.text);
    if (port == null || port < 1024 || port > 65535) {
      notify('Choose a port from 1024 to 65535.', isError: true);
      _port.text = '${_server.port.value}';
      return;
    }
    if (port != _server.port.value) await _server.setPort(port);
  }

  Future<void> _test() async {
    setState(() {
      _isTesting = true;
      _testAnswer = null;
    });
    String answer;
    var failed = false;
    try {
      final response = await http.post(
        Uri.parse('http://127.0.0.1:${_server.port.value}/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${_server.apiKey.value}',
        },
        body: jsonEncode({
          'messages': [
            {'role': 'user', 'content': 'Say hello in one short sentence.'},
          ],
          'max_tokens': 40,
        }),
      );
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      failed = response.statusCode != 200;
      answer = failed
          ? (json['error'] as Map)['message'] as String
          : ((json['choices'] as List).first as Map)['message']['content']
                as String;
    } catch (e) {
      failed = true;
      answer = errorText(e);
    }
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _testFailed = failed;
      _testAnswer = answer;
    });
  }

  Future<void> _renewKey() async {
    final confirmed = await confirm(
      title: 'Make a new key?',
      message:
          'Programs that use the current key stop working until you give them '
          'the new one.',
      action: 'Make a new key',
    );
    if (confirmed) _server.renewKey();
  }

  Future<void> _setAllInterfaces(bool value) async {
    if (value) {
      final confirmed = await confirm(
        title: 'Let other devices connect?',
        message:
            'Every device in your network that has the key can use the model. '
            'The connection is not encrypted, so only do this in a network '
            'you trust.',
        action: 'Allow',
      );
      if (!confirmed) return;
    }
    await _server.setAllInterfaces(value);
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'API',
      description:
          'Other programs on this device can use the loaded model the way they '
          'use the OpenAI API. Code editors, scripts and chat apps work with '
          'it.',
      children: [
        Obx(() {
          final isRunning = _server.isRunning.value;
          final error = _server.errorMessage.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingRow(
                title: 'API server',
                description: _server.isStarting.value
                    ? 'Starting'
                    : !isRunning
                    ? 'Off'
                    : _llm.isLoaded.value
                    ? 'On, and answering with ${_server.modelId}'
                    : _server.canAnswer
                    ? 'On. The first request loads ${_server.modelId}.'
                    : 'On, but there is no model yet',
                isCompact: true,
                child: Switch(
                  value: isRunning,
                  onChanged: _server.isStarting.value
                      ? null
                      : (value) => value ? _server.start() : _server.stop(),
                ),
              ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(error, style: TextStyle(color: context.c.danger)),
                ),
              SettingRow(
                title: 'Address',
                description: 'Also called the base URL.',
                child: CopyField(_address, copiedMessage: 'Address copied.'),
              ),
              SettingRow(
                title: 'Key',
                description: 'Programs have to send this key.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CopyField(
                      _server.apiKey.value,
                      shown: _showKey ? null : '•' * 24,
                      copiedMessage: 'Key copied.',
                      actions: [
                        IconButton(
                          onPressed: () => setState(() => _showKey = !_showKey),
                          icon: Icon(
                            _showKey
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 18,
                          ),
                          tooltip: _showKey ? 'Hide key' : 'Show key',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _renewKey,
                      child: const Text('Make a new key'),
                    ),
                  ],
                ),
              ),
              SettingRow(
                title: 'Require the key',
                description: _server.allInterfaces.value
                    ? 'Always on while other devices can connect.'
                    : 'Without it, any program on this device can use the '
                          'model. Websites are still refused.',
                isCompact: true,
                child: Switch(
                  value: _server.requiresKey.value,
                  onChanged: _server.allInterfaces.value
                      ? null
                      : _server.setRequiresKey,
                ),
              ),
              SettingRow(
                title: 'Let other devices connect',
                description: 'For example your phone, in the same network.',
                isCompact: true,
                child: Switch(
                  value: _server.allInterfaces.value,
                  onChanged: _setAllInterfaces,
                ),
              ),
              SettingRow(
                title: 'Port',
                description: 'Change it when another program uses this one.',
                child: Row(
                  children: [
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: _port,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(5),
                        ],
                        onSubmitted: (_) => _savePort(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      onPressed: _savePort,
                      child: const Text('Save port'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              SectionTitle(
                'Try it',
                trailing: OutlinedButton(
                  onPressed: isRunning && _server.canAnswer && !_isTesting
                      ? _test
                      : null,
                  child: Text(_isTesting ? 'Waiting' : 'Send a test request'),
                ),
              ),
              if (!isRunning || !_server.canAnswer)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    _server.canAnswer
                        ? 'Turn on the API server to send a test request.'
                        : 'Download a model to send a test request.',
                    style: TextStyle(fontSize: 13, color: context.c.muted),
                  ),
                ),
              if (_testAnswer case final answer?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SelectableText(
                    _testFailed ? answer : 'The model answered: $answer',
                    style: TextStyle(
                      height: 1.5,
                      color: _testFailed ? context.c.danger : context.c.text,
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final name in const [
                      'Terminal',
                      'Python',
                      'JavaScript',
                    ])
                      ButtonSegment(value: name, label: Text(name)),
                  ],
                  selected: {_sample},
                  onSelectionChanged: (names) =>
                      setState(() => _sample = names.first),
                ),
              ),
              const SizedBox(height: 14),
              _sampleCode(),
            ],
          );
        }),
      ],
    );
  }

  Widget _sampleCode() {
    const key = 'YOUR_KEY';
    final model = _server.modelId;
    return switch (_sample) {
      'Python' => CodeBlock(
        language: 'python',
        code:
            '''
from openai import OpenAI

client = OpenAI(base_url="$_address", api_key="$key")
answer = client.chat.completions.create(
    model="$model",
    messages=[{"role": "user", "content": "Hello!"}],
)
print(answer.choices[0].message.content)''',
      ),
      'JavaScript' => CodeBlock(
        language: 'javascript',
        code:
            '''
const response = await fetch("$_address/chat/completions", {
  method: "POST",
  headers: {
    "Content-Type": "application/json",
    "Authorization": "Bearer $key",
  },
  body: JSON.stringify({
    model: "$model",
    messages: [{ role: "user", content: "Hello!" }],
  }),
});
const answer = await response.json();
console.log(answer.choices[0].message.content);''',
      ),
      _ => CodeBlock(
        language: 'bash',
        code:
            '''
curl $_address/chat/completions \\
  -H "Content-Type: application/json" \\
  -H "Authorization: Bearer $key" \\
  -d '{"model": "$model", "messages": [{"role": "user", "content": "Hello!"}]}\'''',
      ),
    };
  }
}

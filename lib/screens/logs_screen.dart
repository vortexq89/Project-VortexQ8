import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../services/log_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// What the app did since it started, to find out why something went wrong.
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  final _log = Get.find<LogService>();
  bool _onlyProblems = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageFrame(
        title: 'Logs',
        canGoBack: true,
        description:
            'What the app did since it started. Your messages and the answers '
            'are not in it.',
        actions: [
          OutlinedButton(onPressed: _log.clear, child: const Text('Clear')),
          FilledButton(
            onPressed: () => copyText(_log.exportAll(), 'Logs copied.'),
            child: const Text('Copy all'),
          ),
        ],
        children: [
          Row(
            children: [
              Switch(
                value: _onlyProblems,
                onChanged: (value) => setState(() => _onlyProblems = value),
              ),
              const SizedBox(width: 12),
              const Text('Only warnings and errors'),
            ],
          ),
          const SizedBox(height: 20),
          Obx(() {
            final entries = [
              for (final entry in _log.logs.reversed)
                if (!_onlyProblems || entry.level != 'INFO') entry,
            ];
            if (entries.isEmpty) {
              return Text(
                _onlyProblems ? 'No problems so far.' : 'The log is empty.',
                style: TextStyle(color: context.c.muted),
              );
            }
            return SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        entry.formatted,
                        style: TextStyle(
                          fontFamily: AppFonts.code,
                          fontFeatures: AppFonts.codeFeatures,
                          fontSize: 12.5,
                          height: 1.5,
                          color: switch (entry.level) {
                            'ERROR' => context.c.danger,
                            'WARN' => context.c.warning,
                            _ => context.c.muted,
                          },
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/model_controller.dart';
import '../models/ai_model_info.dart';
import '../models/file_size.dart';
import '../services/model_manager.dart';
import '../services/model_suggestions.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/model_tile.dart';

class ModelsScreen extends StatefulWidget {
  const ModelsScreen({super.key});

  @override
  State<ModelsScreen> createState() => _ModelsScreenState();
}

class _ModelsScreenState extends State<ModelsScreen> {
  final _models = Get.find<ModelController>();
  final _manager = Get.find<ModelManager>();
  ModelPurpose? _filter;

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Models',
      description:
          'A model is the file that writes the answers. Download one, and it '
          'works without a connection from then on.',
      actions: [_addButton(context)],
      children: [
        _folder(context),
        const SizedBox(height: 28),
        Obx(() {
          final downloaded = [
            for (final filename in _manager.downloadedModels)
              _infoFor(filename),
          ];
          final others = [
            for (final model in _manager.catalog)
              if (!_manager.isModelDownloaded(model)) model,
          ];
          final device = _models.device.value;
          final suggestions = device == null
              ? <ModelPurpose, AiModelInfo>{}
              : suggestModels(_manager.catalog, device);
          suggestions.removeWhere((_, model) => !others.contains(model));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (downloaded.isNotEmpty) ...[
                const SectionTitle('On this device'),
                for (final model in downloaded) ModelTile(model: model),
                const SizedBox(height: 36),
              ],
              if (suggestions.isNotEmpty) ...[
                const SectionTitle('Best for this device'),
                Text(
                  _describe(device!),
                  style: TextStyle(color: context.c.muted),
                ),
                const SizedBox(height: 12),
                for (final MapEntry(key: model, value: uses) in _merge(
                  suggestions,
                ).entries)
                  ModelTile(model: model, purpose: uses),
                const SizedBox(height: 36),
              ],
              SectionTitle(downloaded.isEmpty ? 'All models' : 'More models'),
              _filters(),
              const SizedBox(height: 16),
              for (final model in others)
                if (_filter == null || model.purposes.contains(_filter))
                  ModelTile(model: model),
            ],
          );
        }),
      ],
    );
  }

  /// Where models are kept and how much fits there, because they can fill the
  /// drive of the system.
  Widget _folder(BuildContext context) {
    return Obx(() {
      _manager.tick.value; // Changes with the folder
      final free = _manager.freeSpace.value;
      final style = TextStyle(color: context.c.muted);
      if (!_manager.canChooseFolder) {
        return free == null
            ? const SizedBox.shrink()
            : Text('${formatSize(free)} are free.', style: style);
      }
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            [
              'They are kept in ${_manager.modelsDir}',
              if (free != null) ', where ${formatSize(free)} are free',
              '.',
            ].join(),
            style: style,
          ),
          TextButton(
            onPressed: _models.chooseModelsFolder,
            child: const Text('Change folder'),
          ),
        ],
      );
    });
  }

  static String _describe(Device device) {
    final memory = '${device.memoryGb.round()} GB of memory';
    return device.graphicsGb < 3.5
        ? 'It has $memory.'
        : 'It has $memory, and a graphics card with '
              '${device.graphicsGb.round()} GB.';
  }

  /// One entry for each model, with everything it is suggested for.
  Map<AiModelInfo, String> _merge(Map<ModelPurpose, AiModelInfo> suggestions) {
    final uses = <AiModelInfo, List<String>>{};
    for (final MapEntry(key: purpose, value: model) in suggestions.entries) {
      uses.putIfAbsent(model, () => []).add(purpose.title);
    }
    return {
      for (final MapEntry(key: model, value: titles) in uses.entries)
        model:
            titles.first +
            titles.skip(1).map((t) => ', ${t.toLowerCase()}').join(),
    };
  }

  /// A file that was put in the models folder by hand is not in the catalog.
  AiModelInfo _infoFor(String filename) =>
      _models.getModelInfo(filename) ??
      AiModelInfo(
        id: filename,
        name: filename.replaceFirst(
          RegExp(r'\.gguf$', caseSensitive: false),
          '',
        ),
        filename: filename,
        url: 'local',
        sizeGb: 0,
        isCustom: true,
      );

  Widget _filters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final purpose in [null, ...ModelPurpose.values])
          ChoiceChip(
            label: Text(purpose?.title ?? 'All'),
            selected: _filter == purpose,
            showCheckmark: false,
            onSelected: (_) => setState(() => _filter = purpose),
          ),
      ],
    );
  }

  Widget _addButton(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          onPressed: _models.importModelFromFile,
          child: const Text('A .gguf file'),
        ),
        if (!ModelController.isPhone)
          MenuItemButton(
            onPressed: _models.importFromDirectory,
            child: const Text('All models in a folder'),
          ),
        MenuItemButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => const _AddFromLink(),
          ),
          child: const Text('A download link'),
        ),
      ],
      builder: (context, menu, _) => OutlinedButton.icon(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Add your own'),
      ),
    );
  }
}

class _AddFromLink extends StatefulWidget {
  const _AddFromLink();

  @override
  State<_AddFromLink> createState() => _AddFromLinkState();
}

class _AddFromLinkState extends State<_AddFromLink> {
  final _form = GlobalKey<FormState>();
  final _link = TextEditingController();
  final _name = TextEditingController();
  bool _isAdding = false;

  @override
  void dispose() {
    _link.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _isAdding = true);
    final link = directModelLink(_link.text)!;
    final name = _name.text.trim();
    await Get.find<ModelController>().addCustomUrlModel(
      name: name.isEmpty
          ? link.pathSegments.last.replaceFirst(
              RegExp(r'\.gguf$', caseSensitive: false),
              '',
            )
          : name,
      url: link.toString(),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add from a download link'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _link,
                autofocus: true,
                keyboardType: TextInputType.url,
                style: TextStyle(color: context.c.text),
                decoration: const InputDecoration(
                  labelText: 'Link to a .gguf file',
                  helperText:
                      'For example from the files of a model on '
                      'huggingface.co.',
                ),
                validator: (text) => directModelLink(text ?? '') == null
                    ? 'Enter a web address that ends in .gguf.'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                style: TextStyle(color: context.c.text),
                decoration: const InputDecoration(labelText: 'Name (optional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: context.c.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isAdding ? null : _add,
          child: Text(_isAdding ? 'Adding' : 'Add'),
        ),
      ],
    );
  }
}

/// The address of the file itself, or null when [text] is not one. Hugging
/// Face shows a page for a file at the address with "blob" in it.
Uri? directModelLink(String text) {
  final link = Uri.tryParse(text.trim());
  if (link == null || !const ['http', 'https'].contains(link.scheme)) {
    return null;
  }
  if (link.host.isEmpty || !link.path.toLowerCase().endsWith('.gguf')) {
    return null;
  }
  if (link.host != 'huggingface.co') return link;
  final parts = [...link.pathSegments];
  if (parts.length > 3 && parts[2] == 'blob') parts[2] = 'resolve';
  return link.replace(pathSegments: parts);
}

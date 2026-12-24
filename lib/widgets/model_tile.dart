import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/model_controller.dart';
import '../models/ai_model_info.dart';
import '../models/file_size.dart';
import '../services/file_download.dart';
import '../services/llm_service.dart';
import '../services/model_manager.dart';
import '../services/model_suggestions.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// A model with what it needs, its state and the next step for it.
class ModelTile extends StatelessWidget {
  final AiModelInfo model;

  /// What the model is suggested for.
  final String? purpose;
  final bool isSuggested;

  const ModelTile({
    super.key,
    required this.model,
    this.purpose,
    bool? isSuggested,
  }) : isSuggested = isSuggested ?? purpose != null;

  @override
  Widget build(BuildContext context) {
    final models = Get.find<ModelController>();
    final manager = Get.find<ModelManager>();
    final llm = Get.find<LlmService>();
    return Obx(() {
      manager.tick.value; // Changes while something is downloading
      final filename = model.filename;
      final download = manager.downloads[filename];
      final isDownloaded = manager.downloadedModels.contains(filename);
      final isLoaded =
          llm.isLoaded.value &&
          llm.loadedModelPath.value.isNotEmpty &&
          llm.loadedModelFilename == filename;
      final isLoading =
          models.isLoadingModel.value &&
          models.loadingModelFilename.value == filename;

      final Widget action;
      if (download != null) {
        action = OutlinedButton(
          onPressed: () => models.cancelDownload(filename),
          child: const Text('Cancel'),
        );
      } else if (isLoading) {
        action = OutlinedButton(
          onPressed: models.cancelLoadModel,
          child: const Text('Cancel'),
        );
      } else if (isLoaded) {
        action = OutlinedButton(
          onPressed: models.unloadCurrentModel,
          child: const Text('Unload'),
        );
      } else if (isDownloaded) {
        action = FilledButton(
          onPressed: () => models.loadModel(filename),
          child: const Text('Load'),
        );
      } else if (model.url == 'local') {
        action = const SizedBox.shrink();
      } else {
        // Only the suggested models stand out in a long list.
        action = isSuggested
            ? FilledButton(
                onPressed: () => models.downloadModel(model),
                child: const Text('Download'),
              )
            : OutlinedButton(
                onPressed: () => models.downloadModel(model),
                child: const Text('Download'),
              );
      }

      return Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _description(context, models, isDownloaded)),
                const SizedBox(width: 16),
                if (isLoaded) ...[
                  StatusLabel('Loaded', color: context.c.good),
                  const SizedBox(width: 16),
                ],
                action,
                if ((isDownloaded || model.isCustom) && download == null)
                  _menu(context, models, isDownloaded),
              ],
            ),
            if (download != null) _progress(context, download),
            if (isLoading)
              _bar(
                context,
                models.loadingProgress.value,
                models.loadingStatusMsg.value,
              ),
          ],
        ),
      );
    });
  }

  Widget _description(
    BuildContext context,
    ModelController models,
    bool isDownloaded,
  ) {
    final size = model.sizeGb;
    final folder = Get.find<ModelManager>().linkedFolder(model.filename);
    final facts = [
      if (size > 0) '${size.toStringAsFixed(1)} GB',
      if (model.minRamGb > 0) 'needs ${model.minRamGb} GB of memory',
      if (model.license.isNotEmpty) '${model.license} license',
      if (folder != null) 'in $folder',
    ].join(', ');
    final style = TextStyle(fontSize: 13, height: 1.45, color: context.c.muted);
    final device = models.device.value;
    final isTooLarge = mayNotFit(model.loadedGb, device);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (purpose != null)
          Text(purpose!, style: style.copyWith(color: context.c.accent)),
        Text(
          model.name,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        if (model.summary.isNotEmpty) Text(model.summary, style: style),
        if (facts.isNotEmpty) Text(facts, style: style),
        if (isTooLarge)
          Text(
            'May be too large for this device',
            style: style.copyWith(color: context.c.warning),
          )
        else if (size > 0 && (device?.isSlowWith(model) ?? false))
          Text(
            'Slow on this device',
            style: style.copyWith(color: context.c.warning),
          ),
      ],
    );
  }

  Widget _menu(
    BuildContext context,
    ModelController models,
    bool isDownloaded,
  ) {
    // A file in a folder of the user is only taken off the list.
    final isDeleted =
        isDownloaded &&
        Get.find<ModelManager>().linkedFolder(model.filename) == null;
    return PopupMenuButton<VoidCallback>(
      icon: Icon(Icons.more_horiz_rounded, size: 20, color: context.c.muted),
      tooltip: 'Model options',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _delete(models, isDownloaded, isDeleted),
          child: Text(
            isDeleted ? 'Delete' : 'Take off the list',
            style: TextStyle(color: context.c.danger),
          ),
        ),
      ],
    );
  }

  Future<void> _delete(
    ModelController models,
    bool isDownloaded,
    bool isDeleted,
  ) async {
    if (isDeleted) {
      final confirmed = await confirm(
        title: 'Delete this model?',
        message: [
          'The file of ${model.name}',
          if (model.sizeGb > 0) ' (${model.sizeGb.toStringAsFixed(1)} GB)',
          ' is deleted from this device.',
          model.url == 'local'
              ? ' You would have to import it again to use it.'
              : ' You can download it again later.',
        ].join(),
        action: 'Delete',
        isDangerous: true,
      );
      if (!confirmed) return;
    }
    try {
      // A model from a link stays on the list, ready to download again.
      if (model.isCustom && (model.url == 'local' || !isDownloaded)) {
        await models.deleteCustomModel(model);
      } else {
        await models.deleteModel(model.filename);
      }
    } catch (e) {
      notify('The model was not deleted. ${errorText(e)}', isError: true);
    }
  }

  Widget _progress(BuildContext context, FileDownload download) {
    if (download.received == 0) {
      return _bar(
        context,
        null,
        download.isInterrupted
            ? 'No connection to ${download.url.host}. Trying again'
            : 'Starting the download',
      );
    }
    // Not every server says how large the file is.
    final share = download.total > 0
        ? '${(download.progress * 100).toInt()}% of '
              '${formatSize(download.total)}'
        : formatSize(download.received);
    final speed = download.bytesPerSecond;
    final secondsLeft = speed > 0
        ? ((download.total - download.received) / speed).ceil()
        : 0;
    return _bar(
      context,
      download.total > 0 ? download.progress : null,
      download.isInterrupted
          ? '$share. The connection was lost. Trying again'
          : [
              share,
              if (speed > 0) '${formatSize(speed)}/s',
              if (secondsLeft > 0) '${_duration(secondsLeft)} left',
            ].join(', '),
    );
  }

  static String _duration(int seconds) => switch (seconds) {
    >= 3600 => '${seconds ~/ 3600}h ${seconds % 3600 ~/ 60}m',
    >= 60 => '${seconds ~/ 60}m ${seconds % 60}s',
    _ => '${seconds}s',
  };

  Widget _bar(BuildContext context, double? value, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(value: value, minHeight: 4),
          ),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 13, color: context.c.muted)),
        ],
      ),
    );
  }
}

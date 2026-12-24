import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// From this width on, the app shows its navigation at the side.
const wideLayout = 840.0;

bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= wideLayout;

/// Lets services and controllers show a message without a context.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

void notify(String message, {bool isError = false}) {
  final messenger = messengerKey.currentState;
  if (messenger == null) return;
  final width = MediaQuery.sizeOf(messenger.context).width;
  final side = width < 520 ? 16.0 : (width - 480) / 2;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // High enough to leave the message field free
        margin: EdgeInsets.fromLTRB(side, 0, side, 132),
        duration: Duration(seconds: isError ? 8 : 3),
        showCloseIcon: isError,
        content: Text(message),
      ),
    );
}

/// The text of an error without Dart's own "Exception:" in front.
String errorText(Object error) {
  final text = '$error';
  // On Linux, the window to choose files comes from another program.
  if (text.contains('zenity')) {
    return 'Choosing files needs a small program. Install "zenity" or '
        '"kdialog" with your package manager and try again.';
  }
  return text.replaceFirst(RegExp(r'^(Exception|Bad state): '), '');
}

Future<void> copyText(String text, String message) async {
  await Clipboard.setData(ClipboardData(text: text));
  notify(message);
}

/// Opens a web address in the browser. Other kinds of links do nothing, since
/// a model could write one that starts another program.
Future<void> openLink(String? address) async {
  final link = Uri.tryParse(address ?? '');
  if (link == null ||
      !const ['http', 'https', 'mailto'].contains(link.scheme)) {
    return;
  }
  try {
    if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await copyText(link.toString(), 'No browser opened. The link is copied.');
}

/// Asks before something that matters. Closing the question means no.
Future<bool> confirm({
  required String title,
  required String message,
  required String action,
  String cancel = 'Cancel',
  bool isDangerous = false,
}) async {
  final context = Get.context;
  if (context == null) return false;
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(message),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: context.c.muted),
          child: Text(cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: isDangerous
              ? FilledButton.styleFrom(
                  backgroundColor: context.c.danger,
                  foregroundColor: context.c.water,
                )
              : null,
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Title and actions at the top of a page, with the page's content below.
class PageFrame extends StatelessWidget {
  final String title;
  final String? description;
  final List<Widget> actions;
  final List<Widget> children;

  /// Whether the page was opened on top of another one.
  final bool canGoBack;

  const PageFrame({
    super.key,
    required this.title,
    this.description,
    this.actions = const [],
    required this.children,
    this.canGoBack = false,
  });

  @override
  Widget build(BuildContext context) {
    final side = isWide(context) ? 40.0 : 20.0;
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              side,
              isWide(context) ? 36 : 20,
              side,
              48,
            ),
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (canGoBack) ...[
                        IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                          tooltip: 'Back',
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontFamily: AppFonts.display,
                            fontSize: 30,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (actions.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
              if (description != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Text(
                        description!,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          color: context.c.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 28),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A heading inside a page.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A setting: what it is on the left and its control on the right, or below
/// when there is no room.
class SettingRow extends StatelessWidget {
  final String title;
  final String? description;
  final Widget child;

  /// Keeps a small control, such as a switch, next to the title on phones.
  final bool isCompact;

  const SettingRow({
    super.key,
    required this.title,
    this.description,
    required this.child,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        if (description != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              description!,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: context.c.muted,
              ),
            ),
          ),
      ],
    );
    final wide = isWide(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.c.line)),
      ),
      child: wide || isCompact
          ? Row(
              crossAxisAlignment: isCompact
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: label),
                const SizedBox(width: 32),
                if (isCompact) child else Expanded(flex: 6, child: child),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [label, const SizedBox(height: 14), child],
            ),
    );
  }
}

/// A line of a list: a title with a text below it, and a control at the right.
class ListRow extends StatelessWidget {
  final String title;

  /// A short note next to the title.
  final String? label;
  final String description;
  final bool isFaint;
  final VoidCallback? onTap;
  final Widget? trailing;

  const ListRow({
    super.key,
    required this.title,
    this.label,
    required this.description,
    this.isFaint = false,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colours = context.c;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colours.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isFaint ? colours.faint : null,
                          ),
                        ),
                        if (label case final label?)
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colours.faint,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: isFaint ? colours.faint : colours.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 16), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A short state, such as "Loaded", with a dot in its colour.
class StatusLabel extends StatelessWidget {
  final String text;
  final Color color;

  const StatusLabel(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.c.text,
            ),
          ),
        ),
      ],
    );
  }
}

/// A line of code or an address that can be copied.
class CopyField extends StatelessWidget {
  final String text;
  final String copiedMessage;
  final String? shown;
  final List<Widget> actions;

  const CopyField(
    this.text, {
    super.key,
    required this.copiedMessage,
    this.shown,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      decoration: BoxDecoration(
        color: context.c.depth,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              shown ?? text,
              style: const TextStyle(
                fontFamily: AppFonts.code,
                fontFeatures: AppFonts.codeFeatures,
                fontSize: 13,
              ),
            ),
          ),
          ...actions,
          IconButton(
            onPressed: () => copyText(text, copiedMessage),
            icon: const Icon(Icons.copy_rounded, size: 18),
            tooltip: 'Copy',
          ),
        ],
      ),
    );
  }
}

/// A number such as 62431, written as 62,431.
String groupedDigits(int number) =>
    '$number'.replaceAllMapped(RegExp(r'(?<=\d)(?=(?:\d{3})+$)'), (_) => ',');

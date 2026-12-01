import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

Future<bool> showReleaseNotice(String version) async {
  if (await preferences.getReleaseNoticeSeen() == version) return false;
  final confirmed = await dialogs.showCommonDialog<bool>(
    dismissible: false,
    child: const _ReleaseNotice(),
  );
  if (confirmed == true) await preferences.setReleaseNoticeSeen(version);
  return true;
}

class _ReleaseNotice extends StatelessWidget {
  const _ReleaseNotice();

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return AlertDialog(
      title: l.releaseNoticeTitle,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l.releaseNoticeStart),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Center(
            child: ClipRSuperellipse(
              borderRadius: AppRadius.md,
              child: Image.asset(
                'assets/images/icon.png',
                width: 52,
                height: 52,
                excludeFromSemantics: true,
              ),
            ),
          ),
          for (final text in [
            l.releaseNoticeSmart,
            l.releaseNoticeCloud,
            l.releaseNoticeFeedback,
            l.releaseNoticeDesign,
          ])
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text('•', style: TextStyle(color: context.colorScheme.primary)),
                Expanded(child: Text(text)),
              ],
            ),
          Center(child: Text('MoQiu', style: context.listCaptionStyle)),
        ],
      ),
    );
  }
}

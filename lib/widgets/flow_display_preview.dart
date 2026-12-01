import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

class FlowPreview extends StatelessWidget {
  const FlowPreview({
    super.key,
    required this.title,
    required this.infoLabel,
    required this.iconLabel,
    required this.onInfo,
    this.sampleLabel,
    this.expanded = false,
    this.appTitle = appName,
    this.capsuleText,
    this.capsuleColor,
    this.fields = const [],
    this.disconnectLabel,
    this.changeNodeLabel,
  });

  static const _appIcon = 'assets/images/icon.png';
  static const _cloud = Color(0xFF08090B);
  static const _text = Color(0xFFF6F7FB);
  static const _muted = Color(0xFFB0B6C4);

  final String title;
  final String infoLabel;
  final String iconLabel;
  final VoidCallback onInfo;
  final String? sampleLabel;
  final bool expanded;
  final String appTitle;
  final String? capsuleText;
  final Color? capsuleColor;
  final List<({Glyph glyph, String text, Color? color})> fields;
  final String? disconnectLabel;
  final String? changeNodeLabel;

  Widget _icon(double size) => Image.asset(
    _appIcon,
    width: size,
    height: size,
    semanticLabel: iconLabel,
  );

  Widget _action(BuildContext context, String label, {bool primary = false}) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: primary ? _text : const Color(0xFF252931),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: primary ? _cloud : _text),
        ),
      ),
    );
  }

  Widget _capsule(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(color: _cloud, shape: AppShape.full),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            _icon(24),
            if (capsuleText case final text?)
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: capsuleColor ?? _text),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(color: _cloud, shape: AppShape.xxl),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 10,
              children: [
                _icon(32),
                Expanded(
                  child: Text(
                    appTitle,
                    style: AppTextStyle.headline
                        .of(context)
                        .copyWith(color: _text),
                  ),
                ),
              ],
            ),
            if (fields.isNotEmpty) const SizedBox(height: 12),
            for (final field in fields)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    GlyphIcon(field.glyph, size: 16, color: _muted),
                    Expanded(
                      child: Text(
                        field.text,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: field.color ?? _text),
                      ),
                    ),
                  ],
                ),
              ),
            if (disconnectLabel != null || changeNodeLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (disconnectLabel case final label?)
                      _action(context, label),
                    if (changeNodeLabel case final label?)
                      _action(context, label, primary: true),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _phoneTop(BuildContext context, Color ink) {
    return ExcludeSemantics(
      child: Row(
        children: [
          Text(
            '9:41',
            style: AppTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(color: ink),
          ),
          const Spacer(),
          GlyphIcon(AppGlyphs.status, size: 15, color: ink),
          const SizedBox(width: 4),
          GlyphIcon(AppGlyphs.wifi, size: 15, color: ink),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final surface = context.raisedSurfaceLevel.colorOf(colors);
    final sky = Color.alphaBlend(
      colors.primary.withValues(
        alpha: colors.brightness == Brightness.dark ? 0.17 : 0.09,
      ),
      surface,
    );
    return Column(
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text(
                title,
                style: AppTextStyle.subheadline.of(context, emphasized: true),
              ),
            ),
            if (sampleLabel case final label?)
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.end,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            IconButton(
              tooltip: infoLabel,
              onPressed: onInfo,
              icon: const GlyphIcon(AppGlyphs.info, size: 18),
            ),
          ],
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: ShapeDecoration(
            shape: AppShape.xxl,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [sky, surface],
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: expanded ? 0 : 126),
            child: Column(
              children: [
                _phoneTop(context, colors.onSurfaceVariant),
                SizedBox(height: expanded ? 12 : 23),
                Align(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: expanded ? 408 : 180),
                    child: expanded ? _panel(context) : _capsule(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

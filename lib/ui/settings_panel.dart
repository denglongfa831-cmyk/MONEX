import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final label = title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4),
            child: Text(label, style: context.listCaptionStyle),
          ),
        Card(inert: true, shape: AppShape.xl, child: child),
      ],
    );
  }
}

class SettingsSegments<T> extends StatelessWidget {
  const SettingsSegments({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colors),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (option, label) in segments)
                Expanded(
                  child: PressSurface(
                    fill: option == value ? colors.primary : Colors.transparent,
                    shape: AppShape.full,
                    selected: option == value,
                    minimum: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    onPressed: () {
                      if (option != value) onChanged(option);
                    },
                    child: Center(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AppTextStyle.subheadline
                            .of(context)
                            .copyWith(
                              color: option == value
                                  ? colors.onPrimary
                                  : colors.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

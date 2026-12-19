import 'package:flutter/material.dart';

import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/led_dot.dart';

/// A titled block of settings rows on one quiet surface with hairlines
/// between rows. Every settings page is built from these, so all rows share
/// one height, one padding and one icon column.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, this.footer, required this.children});

  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hairline = scheme.onSurface.withValues(alpha: 0.08);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                title!,
                style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.03),
              borderRadius: context.shape.medium,
              border: Border.all(color: hairline),
            ),
            child: ClipRRect(
              borderRadius: context.shape.medium,
              // Rows paint their hover and ripple on this, above the tinted box.
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    for (var i = 0; i < children.length; i++) ...[
                      if (i > 0 && children[i] is! SettingsControl)
                        Divider(height: 1, thickness: 1, indent: 52, color: hairline),
                      children[i],
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(footer!, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }
}

/// One settings row: icon, title, optional subtitle and a trailing control.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.enabled = true,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Opens another page.
  final bool chevron;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fg = enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.38);
    return InkWell(
      onTap: enabled ? onTap : null,
      child: LayoutBuilder(
        builder: (context, c) {
          final small = c.maxWidth < 370;
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final control = trailing;
          final stacked =
              control != null &&
              control is! IconButton &&
              control is! Switch &&
              control is! LedDot &&
              (c.maxWidth < 290 ||
                  control is DropdownButton && c.maxWidth / scale < 395 ||
                  control is SettingsValue && (control.value.length > 16 || c.maxWidth / scale < 325));
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: small ? 12 : 16,
                vertical: control is Switch || control is IconButton ? 7 : 11,
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    SizedBox(
                      width: small ? 20 : 24,
                      child: Icon(icon, size: 20, color: enabled ? scheme.onSurfaceVariant : scheme.outline),
                    ),
                    SizedBox(width: small ? 10 : 12),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: text.bodyLarge?.copyWith(color: fg, fontSize: 15)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.36),
                          ),
                        ],
                        if (stacked) ...[const SizedBox(height: 4), control],
                      ],
                    ),
                  ),
                  if (control != null && !stacked) ...[
                    SizedBox(width: small ? 6 : 12),
                    if (control is SettingsValue)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: c.maxWidth * .40),
                        child: control,
                      )
                    else
                      control,
                  ],
                  if (chevron) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, size: 19, color: scheme.onSurfaceVariant),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A row with a switch; tapping anywhere on the row toggles it.
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.icon,
    this.subtitle,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SettingsTile(
    icon: icon,
    title: title,
    subtitle: subtitle,
    enabled: onChanged != null,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    trailing: Switch(value: value, onChanged: onChanged),
  );
}

/// A full-width control (slider, text field) inside a group, aligned with
/// the row text.
class SettingsControl extends StatelessWidget {
  const SettingsControl({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(52, 0, 16, 12), child: child);
}

/// Small muted value shown on the right of a row (e.g. "4 s", "Off").
class SettingsValue extends StatelessWidget {
  const SettingsValue(this.value, {super.key});

  final String value;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion.d(PrismMotion.short),
    child: Text(
      value,
      key: ValueKey(value),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

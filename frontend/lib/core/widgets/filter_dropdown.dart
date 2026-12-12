import 'package:material_ui/material_ui.dart';

/// Modern dropdown pill for filter toolbars using Material 3 MenuAnchor:
/// always opens strictly below the trigger box, flush left, with clean padding away from scrollbars.
class FilterDropdown<T> extends StatefulWidget {
  final Key? dropdownKey;
  final T? value;
  final String hint;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final IconData? icon;

  const FilterDropdown({
    super.key,
    this.dropdownKey,
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
    this.icon,
  });

  @override
  State<FilterDropdown<T>> createState() => _FilterDropdownState<T>();
}

class _FilterDropdownState<T> extends State<FilterDropdown<T>> {
  final _menuController = MenuController();
  bool _isOpen = false;

  Widget _selectedLabel(BuildContext context) {
    for (final item in widget.items) {
      if (item.value == widget.value) {
        return item.child;
      }
    }
    return Text(
      widget.hint,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = _isOpen
        ? theme.colorScheme.primary
        : (isDark ? const Color(0xFF2D3733) : const Color(0xFFD5DDD9));
    final fillColor =
        isDark ? const Color(0xFF1C2420) : const Color(0xFFFFFFFF);
    final menuBg = isDark ? const Color(0xFF1A221E) : const Color(0xFFFFFFFF);
    final menuBorder =
        isDark ? const Color(0xFF2E3A34) : const Color(0xFFD5DDD9);

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 4),
      onOpen: () => setState(() => _isOpen = true),
      onClose: () => setState(() => _isOpen = false),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(menuBg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(6),
        maximumSize: const WidgetStatePropertyAll(Size(320, 320)),
        minimumSize: const WidgetStatePropertyAll(Size(190, 0)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: menuBorder, width: 1),
          ),
        ),
      ),
      menuChildren: widget.items.map((item) {
        final isSelected = item.value == widget.value;
        return MenuItemButton(
          onPressed: () {
            widget.onChanged(item.value);
          },
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.fromLTRB(14, 10, 24, 10),
            ),
            backgroundColor: WidgetStatePropertyAll(
              isSelected
                  ? theme.colorScheme.primary.withValues(alpha: 0.10)
                  : Colors.transparent,
            ),
          ),
          trailingIcon: isSelected
              ? Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: theme.colorScheme.primary,
                )
              : const SizedBox(width: 16),
          child: DefaultTextStyle(
            style: theme.textTheme.bodySmall!.copyWith(
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
            child: item.child,
          ),
        );
      }).toList(),
      builder: (ctx, controller, _) {
        return InkWell(
          key: widget.dropdownKey,
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: borderColor,
                width: _isOpen ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 16,
                    color: _isOpen
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 138),
                  child: DefaultTextStyle(
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    child: _selectedLabel(ctx),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  _isOpen
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Full-width modern select dropdown for forms (E5 Category, E11 Status):
/// opens strictly below the input box with matching width and clean scrollbar spacing.
class FormSelectDropdown<T> extends StatefulWidget {
  final Key? fieldKey;
  final T? value;
  final String placeholder;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final IconData? prefixIcon;
  final String? errorText;

  const FormSelectDropdown({
    super.key,
    this.fieldKey,
    required this.value,
    this.placeholder = 'Selectează...',
    required this.items,
    required this.onChanged,
    this.prefixIcon,
    this.errorText,
  });

  @override
  State<FormSelectDropdown<T>> createState() => _FormSelectDropdownState<T>();
}

class _FormSelectDropdownState<T> extends State<FormSelectDropdown<T>> {
  final _menuController = MenuController();
  bool _isOpen = false;

  Widget _selectedLabel(BuildContext context) {
    for (final item in widget.items) {
      if (item.value == widget.value) {
        return item.child;
      }
    }
    return Text(
      widget.placeholder,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final enabled = widget.onChanged != null;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final borderColor = hasError
        ? theme.colorScheme.error
        : _isOpen
            ? theme.colorScheme.primary
            : (isDark ? const Color(0xFF2D3733) : const Color(0xFFD5DDD9));
    final fillColor =
        isDark ? const Color(0xFF1E2623) : const Color(0xFFF8FAF9);
    final menuBg = isDark ? const Color(0xFF1A221E) : const Color(0xFFFFFFFF);
    final menuBorder =
        isDark ? const Color(0xFF2E3A34) : const Color(0xFFD5DDD9);

    return LayoutBuilder(
      builder: (context, constraints) {
        final boxWidth =
            constraints.hasBoundedWidth ? constraints.maxWidth : 320.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            MenuAnchor(
              controller: _menuController,
              crossAxisUnconstrained: false,
              alignmentOffset: const Offset(0, 4),
              onOpen: () => setState(() => _isOpen = true),
              onClose: () => setState(() => _isOpen = false),
              style: MenuStyle(
                backgroundColor: WidgetStatePropertyAll(menuBg),
                surfaceTintColor:
                    const WidgetStatePropertyAll(Colors.transparent),
                elevation: const WidgetStatePropertyAll(6),
                minimumSize: WidgetStatePropertyAll(Size(boxWidth, 0)),
                maximumSize: WidgetStatePropertyAll(Size(boxWidth, 300)),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(vertical: 6),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: menuBorder, width: 1),
                  ),
                ),
              ),
              menuChildren: widget.items.map((item) {
                final isSelected = item.value == widget.value;
                return MenuItemButton(
                  onPressed: enabled
                      ? () => widget.onChanged?.call(item.value)
                      : null,
                  style: ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.fromLTRB(
                        14,
                        10,
                        widget.items.length > 6 ? 22 : 14,
                        10,
                      ),
                    ),
                    backgroundColor: WidgetStatePropertyAll(
                      isSelected
                          ? theme.colorScheme.primary.withValues(alpha: 0.10)
                          : Colors.transparent,
                    ),
                  ),
                  trailingIcon: isSelected
                      ? Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: theme.colorScheme.primary,
                        )
                      : const SizedBox(width: 16),
                  child: DefaultTextStyle(
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w400,
                    ),
                    child: item.child,
                  ),
                );
              }).toList(),
              builder: (ctx, controller, _) {
                return InkWell(
                  key: widget.fieldKey,
                  borderRadius: BorderRadius.circular(10),
                  onTap: !enabled
                      ? null
                      : () {
                          if (controller.isOpen) {
                            controller.close();
                          } else {
                            controller.open();
                          }
                        },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: borderColor,
                        width: _isOpen ? 1.6 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (widget.prefixIcon != null) ...[
                          Icon(
                            widget.prefixIcon,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: DefaultTextStyle(
                            style: theme.textTheme.bodyMedium!.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            child: _selectedLabel(ctx),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          _isOpen
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (hasError) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  widget.errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

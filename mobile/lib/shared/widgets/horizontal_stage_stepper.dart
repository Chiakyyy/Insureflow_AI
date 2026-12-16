import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

// Displays a connected horizontal multi-step progress indicator.
class HorizontalStageStepper extends StatelessWidget {
  const HorizontalStageStepper({
    super.key,
    required this.steps,
    required this.currentIndex,
  });

  final List<String> steps;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final spacing = context.appSpacing;

    return Row(
      children: List.generate(steps.length, (index) {
        final isDone = index < currentIndex;
        final isActive = index == currentIndex;
        final nodeColor = isDone || isActive ? colors.tealAccent : colors.border;

        return Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 2,
                      color: index == 0
                          ? Colors.transparent
                          : (index <= currentIndex
                              ? colors.tealAccent
                              : colors.border),
                    ),
                  ),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: isDone || isActive ? nodeColor : colors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: nodeColor, width: 2),
                    ),
                    child: Center(
                      child: isDone
                          ? const Icon(Icons.check, size: 12, color: Colors.white)
                          : Text(
                              '${index + 1}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isActive
                                    ? Colors.white
                                    : colors.textMuted,
                              ),
                            ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 2,
                      color: index == steps.length - 1
                          ? Colors.transparent
                          : (index < currentIndex
                              ? colors.tealAccent
                              : colors.border),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.xs),
              Text(
                steps[index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? colors.textPrimary : colors.textMuted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

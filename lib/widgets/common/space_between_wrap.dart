import 'package:flutter/material.dart';

/// Full-width [Wrap] with [WrapAlignment.spaceBetween] and a guaranteed minimum
/// horizontal gap [spacing] so left and right labels never collapse together
/// inside `Column(crossAxisAlignment: CrossAxisAlignment.start)`.
class SpaceBetweenWrap extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  final double runSpacing;
  final WrapCrossAlignment crossAxisAlignment;

  const SpaceBetweenWrap({
    super.key,
    required this.children,
    this.spacing = 8.0,
    this.runSpacing = 6.0,
    this.crossAxisAlignment = WrapCrossAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: spacing,
        runSpacing: runSpacing,
        crossAxisAlignment: crossAxisAlignment,
        children: children,
      ),
    );
  }
}

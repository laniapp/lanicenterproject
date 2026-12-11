import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

/// Grey rows in the shape of a list, instead of a blank spinner.
class PosRowSkeleton extends StatelessWidget {
  const PosRowSkeleton({super.key, this.rows = 6});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < rows; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == rows - 1 ? 0 : 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: LaniOcean.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const SizedBox(height: 64, width: double.infinity),
            ),
          ),
      ],
    );
  }
}

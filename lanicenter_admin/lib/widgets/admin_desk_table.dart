import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

bool adminIsDesktop(BuildContext context) =>
    LaniBreakpoints.isDesktop(MediaQuery.sizeOf(context).width);

class AdminDeskColumn {
  const AdminDeskColumn(this.label, {this.flex = 1, this.numeric = false});

  final String label;
  final int flex;
  final bool numeric;
}

class AdminDeskRowData {
  const AdminDeskRowData({required this.cells, this.onTap});

  final List<Widget> cells;
  final VoidCallback? onTap;
}

/// Desktop record table. Rows open on tap. Digits stay tabular.
/// The white card hugs the last row — it does not stretch to fill the pane.
class AdminDeskTable extends StatelessWidget {
  const AdminDeskTable({
    super.key,
    required this.columns,
    required this.rows,
  });

  final List<AdminDeskColumn> columns;
  final List<AdminDeskRowData> rows;

  @override
  Widget build(BuildContext context) {
    final fill = LaniSurfaces.fillOf(context);
    final divider = Theme.of(context).colorScheme.outlineVariant
        .withValues(alpha: 0.45);
    final header = ColoredBox(
      color: LaniColors.canvas,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: _DeskLine(
          columns: columns,
          cells: [
            for (final column in columns)
              Text(
                column.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: column.numeric ? TextAlign.end : TextAlign.start,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: LaniOcean.muted,
                  letterSpacing: 0.1,
                ),
              ),
          ],
        ),
      ),
    );

    Widget card(Widget child) {
      return DecoratedBox(
        decoration: LaniSurfaces.card(color: fill),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
          child: child,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.maxHeight.isFinite;
        if (bounded) {
          // Scroll rows inside the pane so pagination under the table never
          // overflows (audit logs: BOTTOM OVERFLOWED BY 7.0 PIXELS).
          return Align(
            alignment: AlignmentDirectional.topCenter,
            child: card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: rows.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 1,
                        color: divider,
                      ),
                      itemBuilder: (context, i) => _DeskInkRow(
                        columns: columns,
                        row: rows[i],
                        index: i,
                        fill: fill,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Align(
          alignment: AlignmentDirectional.topCenter,
          child: card(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                header,
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, thickness: 1, color: divider),
                  _DeskInkRow(
                    columns: columns,
                    row: rows[i],
                    index: i,
                    fill: fill,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeskInkRow extends StatefulWidget {
  const _DeskInkRow({
    required this.columns,
    required this.row,
    required this.index,
    required this.fill,
  });

  final List<AdminDeskColumn> columns;
  final AdminDeskRowData row;
  final int index;
  final Color fill;

  @override
  State<_DeskInkRow> createState() => _DeskInkRowState();
}

class _DeskInkRowState extends State<_DeskInkRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return LaniFadeRise(
      delay: Duration(milliseconds: 28 * widget.index.clamp(0, 14)),
      child: MouseRegion(
        cursor: widget.row.onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          color: _hover ? LaniStaff.primarySoft : widget.fill,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.row.onTap == null
                  ? null
                  : () {
                      LaniMotion.lightHaptic();
                      widget.row.onTap!();
                    },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: _DeskLine(
                  columns: widget.columns,
                  cells: widget.row.cells,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeskLine extends StatelessWidget {
  const _DeskLine({required this.columns, required this.cells});

  final List<AdminDeskColumn> columns;
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < columns.length; i++)
          Expanded(
            flex: columns[i].flex,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: i == columns.length - 1 ? 0 : 12,
              ),
              child: Align(
                alignment: columns[i].numeric
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: i < cells.length ? cells[i] : const SizedBox.shrink(),
              ),
            ),
          ),
      ],
    );
  }
}

Widget adminDeskText(
  String text, {
  bool strong = false,
  bool numeric = false,
  Color? color,
}) {
  return Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: numeric ? TextAlign.end : TextAlign.start,
    style: TextStyle(
      fontSize: 14,
      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
      color: color ?? LaniOcean.ink,
      fontFeatures: numeric ? const [FontFeature.tabularFigures()] : null,
    ),
  );
}

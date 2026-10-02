import 'package:flutter/material.dart';
import '../helpers/safe_date_format.dart';
import '../helpers/app_localizations.dart';

class ReportFilterBar extends StatefulWidget {
  final Function(DateTimeRange?) onDateRangeChanged;

  const ReportFilterBar({super.key, required this.onDateRangeChanged});
  @override
  State<ReportFilterBar> createState() => _ReportFilterBarState();
}

class _ReportFilterBarState extends State<ReportFilterBar> {
  DateTimeRange? _dateRange;
  Future<void> _selectDateRange() async {
    final newDateRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _dateRange,
    );
    if (newDateRange != null) {
      setState(() {
        _dateRange = newDateRange;
      });
      widget.onDateRangeChanged(_dateRange);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ElevatedButton.icon(
            icon: const Icon(Icons.date_range),
            label: Text(_dateRange == null
                ? (AppLocalizations.of(context)?.selectDateRange ?? AppLocalizations.of(context)?.translate('select_date_range') ?? 'Select Date Range')
                : SafeDateFormat.range(_dateRange!.start, _dateRange!.end)),
            onPressed: _selectDateRange,
          ),
          if (_dateRange != null)
            IconButton(
              icon: const Icon(Icons.clear, color: Colors.red),
              tooltip: AppLocalizations.of(context)?.clear ?? AppLocalizations.of(context)?.translate('clear_date_range') ?? 'Clear Date Range',
         
              onPressed: () {
                setState(() {
                  _dateRange = null;
                });
                widget.onDateRangeChanged(null);
              },
          
            ),
        ],
      ),
    );
  }
}
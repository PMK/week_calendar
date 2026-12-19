part of 'main.dart';

class _SettingsSideSheet extends StatefulWidget {
  const _SettingsSideSheet({
    required this.calendarAccounts,
    required this.enabledCalendarIds,
    required this.weekStartDay,
    required this.weekLayout,
    required this.calendarSystem,
    required this.themePreference,
    required this.textSize,
    required this.margins,
    required this.showEndTimeDisplay,
    required this.twoLineEventNames,
    required this.showNoteIcon,
    required this.showWeekNumberInIcon,
    required this.showBirthdays,
    required this.showTasks,
    required this.defaultAlertOption,
    required this.appVersion,
    required this.loadCalendarAccounts,
    required this.onRefresh,
    required this.onRefreshArmed,
    required this.onCalendarEnabledIdsChanged,
    required this.onWeekStartDayChanged,
    required this.onWeekLayoutChanged,
    required this.onCalendarSystemChanged,
    required this.onThemePreferenceChanged,
    required this.onTextSizeChanged,
    required this.onMarginsChanged,
    required this.onShowEndTimeDisplayChanged,
    required this.onTwoLineEventNamesChanged,
    required this.onShowNoteIconChanged,
    required this.onShowWeekNumberInIconChanged,
    required this.onShowBirthdaysChanged,
    required this.onShowTasksChanged,
    required this.onDefaultAlertOptionChanged,
    required this.onJumpToWeek,
  });

  final List<_CalendarAccount> calendarAccounts;
  final Set<String> enabledCalendarIds;
  final _WeekStartDay weekStartDay;
  final _WeekLayout weekLayout;
  final CalendarSystem calendarSystem;
  final _ThemePreference themePreference;
  final _TextSize textSize;
  final _Margins margins;
  final bool showEndTimeDisplay;
  final bool twoLineEventNames;
  final bool showNoteIcon;
  final bool showWeekNumberInIcon;
  final bool showBirthdays;
  final bool showTasks;
  final _AlertOption defaultAlertOption;
  final String appVersion;
  final Future<List<_CalendarAccount>> Function() loadCalendarAccounts;
  final Future<void> Function() onRefresh;
  final VoidCallback onRefreshArmed;
  final ValueChanged<Set<String>> onCalendarEnabledIdsChanged;
  final ValueChanged<_WeekStartDay> onWeekStartDayChanged;
  final ValueChanged<_WeekLayout> onWeekLayoutChanged;
  final ValueChanged<CalendarSystem> onCalendarSystemChanged;
  final ValueChanged<_ThemePreference> onThemePreferenceChanged;
  final ValueChanged<_TextSize> onTextSizeChanged;
  final ValueChanged<_Margins> onMarginsChanged;
  final ValueChanged<bool> onShowEndTimeDisplayChanged;
  final ValueChanged<bool> onTwoLineEventNamesChanged;
  final ValueChanged<bool> onShowNoteIconChanged;
  final ValueChanged<bool> onShowWeekNumberInIconChanged;
  final Future<bool> Function(bool) onShowBirthdaysChanged;
  final Future<bool> Function(bool) onShowTasksChanged;
  final ValueChanged<_AlertOption> onDefaultAlertOptionChanged;
  final ValueChanged<BuildContext> onJumpToWeek;

  @override
  State<_SettingsSideSheet> createState() => _SettingsSideSheetState();
}

class _SettingsSideSheetState extends State<_SettingsSideSheet>
    with SingleTickerProviderStateMixin {
  late List<_CalendarAccount> _calendarAccounts;
  late Set<String> _enabledCalendarIds;
  late _WeekStartDay _weekStartDay;
  late _WeekLayout _weekLayout;
  late CalendarSystem _calendarSystem;
  late _ThemePreference _themePreference;
  late _TextSize _textSize;
  late _Margins _margins;
  late bool _showEndTimeDisplay;
  late bool _twoLineEventNames;
  late bool _showNoteIcon;
  late bool _showWeekNumberInIcon;
  late bool _showBirthdays;
  late bool _showTasks;
  late _AlertOption _defaultAlertOption;
  var _isCalendarAccountsLoading = false;
  var _horizontalDragDistance = 0.0;
  var _isClosingFromSwipe = false;
  late final _pullExtent = AnimationController.unbounded(vsync: this);
  final _listScrollController = ScrollController();
  int? _pullPointer;
  var _pullSlop = Offset.zero;
  var _pullDistance = 0.0;
  var _isPulling = false;
  var _isRefreshArmed = false;
  var _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _calendarAccounts = widget.calendarAccounts;
    _enabledCalendarIds = Set<String>.of(widget.enabledCalendarIds);
    _weekStartDay = widget.weekStartDay;
    _weekLayout = widget.weekLayout;
    _calendarSystem = widget.calendarSystem;
    _themePreference = widget.themePreference;
    _textSize = widget.textSize;
    _margins = widget.margins;
    _showEndTimeDisplay = widget.showEndTimeDisplay;
    _twoLineEventNames = widget.twoLineEventNames;
    _showNoteIcon = widget.showNoteIcon;
    _showWeekNumberInIcon = widget.showWeekNumberInIcon;
    _showBirthdays = widget.showBirthdays;
    _showTasks = widget.showTasks;
    _defaultAlertOption = widget.defaultAlertOption;
  }

  @override
  void dispose() {
    _pullExtent.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  double get _refreshThreshold => MediaQuery.sizeOf(context).height * 0.05;

  void _handlePullPointerDown(PointerDownEvent event) {
    if (_pullPointer != null || _isRefreshing) {
      return;
    }
    _pullPointer = event.pointer;
    _pullSlop = Offset.zero;
    _pullDistance = 0;
  }

  void _handlePullPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pullPointer) {
      return;
    }

    if (!_isPulling) {
      _pullSlop += event.delta;
      if (_pullSlop.distance <= kTouchSlop) {
        return;
      }
      final isAtTop =
          !_listScrollController.hasClients ||
          _listScrollController.position.pixels <= 0;
      final isPullingDown =
          _pullSlop.dy > 0 && _pullSlop.dy.abs() > _pullSlop.dx.abs();
      if (!isAtTop || !isPullingDown || _isClosingFromSwipe) {
        _pullPointer = null;
        return;
      }
      _pullExtent.stop();
      setState(() {
        _isPulling = true;
      });
    }

    final threshold = _refreshThreshold;
    _pullDistance = (_pullDistance + event.delta.dy).clamp(
      0.0,
      double.infinity,
    );
    _pullExtent.value = _pullDistance <= threshold
        ? _pullDistance
        : threshold + (_pullDistance - threshold) * 0.25;

    final isArmed = _pullDistance >= threshold;
    if (isArmed != _isRefreshArmed) {
      setState(() {
        _isRefreshArmed = isArmed;
      });
      if (isArmed) {
        widget.onRefreshArmed();
      }
    }
  }

  void _handlePullPointerEnd(PointerEvent event) {
    if (event.pointer != _pullPointer) {
      return;
    }
    _pullPointer = null;
    if (!_isPulling) {
      return;
    }

    final shouldRefresh = _isRefreshArmed;
    setState(() {
      _isPulling = false;
      _isRefreshArmed = false;
      _isRefreshing = shouldRefresh;
    });
    if (shouldRefresh) {
      unawaited(_refresh());
    } else {
      _hidePullIndicator();
    }
  }

  Future<void> _refresh() async {
    unawaited(
      _pullExtent.animateTo(
        _refreshThreshold,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      ),
    );
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
        _hidePullIndicator();
      }
    }
  }

  void _hidePullIndicator() {
    _pullExtent.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildPullRefreshIndicator(ColorScheme colorScheme) {
    return AnimatedBuilder(
      animation: _pullExtent,
      builder: (context, child) {
        final extent = _pullExtent.value.clamp(0.0, double.infinity);
        final progress = (extent / _refreshThreshold).clamp(0.0, 1.0);

        return ClipRect(
          child: SizedBox(
            key: const ValueKey('settings-pull-refresh-indicator'),
            height: extent,
            child: OverflowBox(
              minWidth: 0,
              minHeight: 0,
              maxHeight: 40,
              child: Opacity(
                opacity: progress,
                child: _isRefreshing
                    ? SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colorScheme.primary,
                        ),
                      )
                    : Transform.rotate(
                        angle: progress * 2 * 3.141592653589793,
                        child: Icon(
                          Icons.refresh,
                          semanticLabel: 'Pull to refresh calendars',
                          color: _isRefreshArmed
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final sheetWidth = mediaSize.width < 420 ? mediaSize.width * 0.92 : 400.0;
    final colorScheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: sheetWidth,
          height: double.infinity,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) {
              _horizontalDragDistance = 0;
            },
            onHorizontalDragUpdate: (details) {
              if (_isClosingFromSwipe) {
                return;
              }
              _horizontalDragDistance += details.delta.dx;
              if (_horizontalDragDistance > 96) {
                _horizontalDragDistance = 0;
                _isClosingFromSwipe = true;
                Navigator.of(context).pop();
              }
            },
            onHorizontalDragEnd: (details) {
              if (!_isClosingFromSwipe &&
                  (details.primaryVelocity ?? 0) > 250) {
                _isClosingFromSwipe = true;
                Navigator.of(context).pop();
              }
            },
            child: Material(
              key: const ValueKey('settings-side-sheet'),
              color: colorScheme.surface,
              elevation: 3,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(28),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Settings',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('close-settings-button'),
                          tooltip: 'Close settings',
                          onPressed: () {
                            Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  _buildPullRefreshIndicator(colorScheme),
                  Expanded(
                    child: Listener(
                      onPointerDown: _handlePullPointerDown,
                      onPointerMove: _handlePullPointerMove,
                      onPointerUp: _handlePullPointerEnd,
                      onPointerCancel: _handlePullPointerEnd,
                      child:
                          NotificationListener<OverscrollIndicatorNotification>(
                            onNotification: (notification) {
                              if (notification.leading) {
                                notification.disallowIndicator();
                              }
                              return false;
                            },
                            child: ListView(
                              controller: _listScrollController,
                              physics: _isPulling
                                  ? const NeverScrollableScrollPhysics()
                                  : null,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              children: [
                                ListTile(
                                  key: const ValueKey(
                                    'settings-calendars-item',
                                  ),
                                  leading: const Icon(Icons.calendar_month),
                                  title: const Text('Calendars'),
                                  subtitle: Text(
                                    '${_enabledCalendarIds.length} selected',
                                    key: const ValueKey(
                                      'settings-calendars-subtitle',
                                    ),
                                  ),
                                  trailing: _isCalendarAccountsLoading
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.chevron_right),
                                  onTap: _isCalendarAccountsLoading
                                      ? null
                                      : _showCalendarsBottomSheet,
                                ),
                                ListTile(
                                  key: const ValueKey(
                                    'settings-jump-to-week-item',
                                  ),
                                  leading: const Icon(Icons.today_outlined),
                                  title: const Text('Jump to week'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () {
                                    widget.onJumpToWeek(context);
                                  },
                                ),
                                const SizedBox(height: 8),
                                ListTile(
                                  key: const ValueKey(
                                    'settings-week-start-item',
                                  ),
                                  leading: const Icon(Icons.calendar_view_week),
                                  title: const Text('Week starts on'),
                                  subtitle: Text(
                                    _weekStartDay.label,
                                    key: const ValueKey(
                                      'settings-week-start-subtitle',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: _showWeekStartDialog,
                                ),
                                ListTile(
                                  key: const ValueKey(
                                    'settings-calendar-type-item',
                                  ),
                                  leading: const Icon(
                                    Icons.calendar_month_outlined,
                                  ),
                                  title: const Text('Calendar type'),
                                  trailing: DropdownButton<CalendarSystem>(
                                    key: const ValueKey(
                                      'settings-calendar-type-dropdown',
                                    ),
                                    value: _calendarSystem,
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      for (final system
                                          in CalendarSystem.values)
                                        DropdownMenuItem(
                                          value: system,
                                          child: Text(system.label),
                                        ),
                                    ],
                                    onChanged: (system) {
                                      if (system == null ||
                                          system == _calendarSystem) {
                                        return;
                                      }
                                      setState(() {
                                        _calendarSystem = system;
                                      });
                                      widget.onCalendarSystemChanged(system);
                                    },
                                  ),
                                ),
                                ListTile(
                                  key: const ValueKey(
                                    'settings-week-layout-item',
                                  ),
                                  leading: const Icon(
                                    Icons.view_agenda_outlined,
                                  ),
                                  title: const Text('Week layout'),
                                  subtitle: Text(
                                    _weekLayout.label,
                                    key: const ValueKey(
                                      'settings-week-layout-subtitle',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: _showWeekLayoutDialog,
                                ),
                                ListTile(
                                  key: const ValueKey('settings-theme-item'),
                                  leading: const Icon(Icons.contrast),
                                  title: const Text('Theme'),
                                  subtitle: Text(
                                    _themePreference.label,
                                    key: const ValueKey(
                                      'settings-theme-subtitle',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: _showThemeDialog,
                                ),
                                ListTile(
                                  key: const ValueKey(
                                    'settings-text-size-item',
                                  ),
                                  leading: const Icon(Icons.format_size),
                                  title: const Text('Text size'),
                                  subtitle: Text(
                                    _textSize.label,
                                    key: const ValueKey(
                                      'settings-text-size-subtitle',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: _showTextSizeDialog,
                                ),
                                ListTile(
                                  key: const ValueKey('settings-margins-item'),
                                  leading: const Icon(Icons.padding_outlined),
                                  title: const Text('Margins'),
                                  trailing: DropdownButton<_Margins>(
                                    key: const ValueKey(
                                      'settings-margins-dropdown',
                                    ),
                                    value: _margins,
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      for (final margins in _Margins.values)
                                        DropdownMenuItem(
                                          value: margins,
                                          child: Text(margins.label),
                                        ),
                                    ],
                                    onChanged: (margins) {
                                      if (margins == null ||
                                          margins == _margins) {
                                        return;
                                      }
                                      setState(() {
                                        _margins = margins;
                                      });
                                      widget.onMarginsChanged(margins);
                                    },
                                  ),
                                ),
                                ListTile(
                                  key: const ValueKey(
                                    'settings-default-alert-item',
                                  ),
                                  leading: const Icon(
                                    Icons.notifications_outlined,
                                  ),
                                  title: const Text('Default alert'),
                                  subtitle: Text(
                                    _defaultAlertOption.label,
                                    key: const ValueKey(
                                      'settings-default-alert-subtitle',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: _showDefaultAlertDialog,
                                ),
                                SwitchListTile(
                                  key: const ValueKey(
                                    'settings-end-time-display-item',
                                  ),
                                  secondary: const Icon(Icons.schedule),
                                  title: const Text('End time display'),
                                  value: _showEndTimeDisplay,
                                  onChanged: (value) {
                                    setState(() {
                                      _showEndTimeDisplay = value;
                                    });
                                    widget.onShowEndTimeDisplayChanged(value);
                                  },
                                ),
                                SwitchListTile(
                                  key: const ValueKey(
                                    'settings-two-line-event-names-item',
                                  ),
                                  secondary: const Icon(Icons.wrap_text),
                                  title: const Text('2-line event name'),
                                  value: _twoLineEventNames,
                                  onChanged: (value) {
                                    setState(() {
                                      _twoLineEventNames = value;
                                    });
                                    widget.onTwoLineEventNamesChanged(value);
                                  },
                                ),
                                SwitchListTile(
                                  key: const ValueKey(
                                    'settings-note-icon-item',
                                  ),
                                  secondary: const Icon(
                                    Icons.sticky_note_2_outlined,
                                  ),
                                  title: const Text('Show note icon'),
                                  value: _showNoteIcon,
                                  onChanged: (value) {
                                    setState(() {
                                      _showNoteIcon = value;
                                    });
                                    widget.onShowNoteIconChanged(value);
                                  },
                                ),
                                SwitchListTile(
                                  key: const ValueKey(
                                    'settings-week-number-icon-item',
                                  ),
                                  secondary: const Icon(
                                    Icons.calendar_today_outlined,
                                  ),
                                  title: const Text('Show week number in icon'),
                                  value: _showWeekNumberInIcon,
                                  onChanged: (value) {
                                    setState(() {
                                      _showWeekNumberInIcon = value;
                                    });
                                    widget.onShowWeekNumberInIconChanged(value);
                                  },
                                ),
                                SwitchListTile(
                                  key: const ValueKey(
                                    'settings-birthdays-item',
                                  ),
                                  secondary: const Icon(Icons.cake_outlined),
                                  title: const Text('Show birthdays'),
                                  value: _showBirthdays,
                                  onChanged: (value) async {
                                    setState(() {
                                      _showBirthdays = value;
                                    });
                                    final isEnabled = await widget
                                        .onShowBirthdaysChanged(value);
                                    if (mounted) {
                                      setState(() {
                                        _showBirthdays = isEnabled;
                                      });
                                    }
                                  },
                                ),
                                SwitchListTile(
                                  key: const ValueKey('settings-tasks-item'),
                                  secondary: const Icon(
                                    Icons.task_alt_outlined,
                                  ),
                                  title: const Text('Show tasks'),
                                  value: _showTasks,
                                  onChanged: (value) async {
                                    setState(() {
                                      _showTasks = value;
                                    });
                                    final isEnabled = await widget
                                        .onShowTasksChanged(value);
                                    if (mounted) {
                                      setState(() {
                                        _showTasks = isEnabled;
                                      });
                                    }
                                  },
                                ),
                                const Divider(height: 32),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    8,
                                  ),
                                  child: Text(
                                    'About',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: colorScheme.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                ListTile(
                                  key: const ValueKey('settings-version-item'),
                                  leading: const Icon(Icons.info_outline),
                                  title: const Text('Version'),
                                  subtitle: Text(widget.appVersion),
                                ),
                              ],
                            ),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCalendarsBottomSheet() async {
    setState(() {
      _isCalendarAccountsLoading = true;
    });

    final loadedCalendarAccounts = await widget.loadCalendarAccounts();

    if (!mounted) {
      return;
    }

    final loadedCalendarIds = _calendarIdsForAccounts(loadedCalendarAccounts);
    final hasSelectionForLoadedCalendars = _enabledCalendarIds.any(
      loadedCalendarIds.contains,
    );

    setState(() {
      _isCalendarAccountsLoading = false;
      _calendarAccounts = loadedCalendarAccounts;

      if (loadedCalendarIds.isNotEmpty && !hasSelectionForLoadedCalendars) {
        _enabledCalendarIds = _defaultEnabledCalendarIds(
          loadedCalendarAccounts,
        );
      }
    });

    final enabledCalendarIds = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return _CalendarsBottomSheet(
          accounts: _calendarAccounts,
          enabledCalendarIds: _enabledCalendarIds,
        );
      },
    );

    if (enabledCalendarIds == null) {
      return;
    }

    setState(() {
      _enabledCalendarIds = enabledCalendarIds;
    });
    widget.onCalendarEnabledIdsChanged(Set<String>.of(enabledCalendarIds));
  }

  Set<String> _calendarIdsForAccounts(List<_CalendarAccount> accounts) {
    return {
      for (final account in accounts)
        for (final calendar in account.calendars) calendar.id,
    };
  }

  Set<String> _defaultEnabledCalendarIds(List<_CalendarAccount> accounts) {
    return {
      for (final account in accounts)
        for (final calendar in account.calendars)
          if (calendar.defaultEnabled) calendar.id,
    };
  }

  Future<void> _showWeekStartDialog() async {
    var selectedWeekStartDay = _weekStartDay;

    final weekStartDay = await showDialog<_WeekStartDay>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Week starts on'),
              content: RadioGroup<_WeekStartDay>(
                groupValue: selectedWeekStartDay,
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }
                  setDialogState(() {
                    selectedWeekStartDay = value;
                  });
                },
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioListTile<_WeekStartDay>(
                      key: ValueKey('week-start-monday-option'),
                      title: Text('Monday'),
                      value: _WeekStartDay.monday,
                    ),
                    RadioListTile<_WeekStartDay>(
                      key: ValueKey('week-start-sunday-option'),
                      title: Text('Sunday'),
                      value: _WeekStartDay.sunday,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Cancel'),
                ),
                TextButton(
                  key: const ValueKey('week-start-done-button'),
                  onPressed: () {
                    Navigator.of(context).pop(selectedWeekStartDay);
                  },
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );

    if (weekStartDay == null) {
      return;
    }

    setState(() {
      _weekStartDay = weekStartDay;
    });
    widget.onWeekStartDayChanged(weekStartDay);
  }

  Future<void> _showWeekLayoutDialog() async {
    final weekLayout = await showDialog<_WeekLayout>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Week layout'),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          content: RadioGroup<_WeekLayout>(
            groupValue: _weekLayout,
            onChanged: (value) => Navigator.of(context).pop(value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final layout in _WeekLayout.values)
                  RadioListTile<_WeekLayout>(
                    key: ValueKey('week-layout-${layout.name}-option'),
                    value: layout,
                    title: Text(layout.label),
                    subtitle: Text(layout.description),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );

    if (weekLayout == null || weekLayout == _weekLayout) {
      return;
    }

    setState(() {
      _weekLayout = weekLayout;
    });
    widget.onWeekLayoutChanged(weekLayout);
  }

  Future<void> _showTextSizeDialog() async {
    final textSize = await showDialog<_TextSize>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Text size'),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          content: RadioGroup<_TextSize>(
            groupValue: _textSize,
            onChanged: (value) => Navigator.of(context).pop(value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final size in _TextSize.values)
                  RadioListTile<_TextSize>(
                    key: ValueKey('text-size-${size.name}-option'),
                    value: size,
                    title: Text(
                      size.label,
                      textScaler: TextScaler.linear(size.scale),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );

    if (textSize == null || textSize == _textSize) {
      return;
    }

    setState(() {
      _textSize = textSize;
    });
    widget.onTextSizeChanged(textSize);
  }

  Future<void> _showThemeDialog() async {
    var selectedThemePreference = _themePreference;

    final themePreference = await showDialog<_ThemePreference>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Theme'),
              content: DropdownButtonFormField<_ThemePreference>(
                key: const ValueKey('theme-select-field'),
                initialValue: selectedThemePreference,
                decoration: const InputDecoration(
                  labelText: 'Theme',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final preference in _ThemePreference.values)
                    DropdownMenuItem(
                      value: preference,
                      child: Text(preference.label),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }
                  setDialogState(() {
                    selectedThemePreference = value;
                  });
                },
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Cancel'),
                ),
                TextButton(
                  key: const ValueKey('theme-done-button'),
                  onPressed: () {
                    Navigator.of(context).pop(selectedThemePreference);
                  },
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );

    if (themePreference == null) {
      return;
    }

    setState(() {
      _themePreference = themePreference;
    });
    widget.onThemePreferenceChanged(themePreference);
  }

  Future<void> _showDefaultAlertDialog() async {
    var selectedAlertOption = _defaultAlertOption;

    final defaultAlertOption = await showDialog<_AlertOption>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Default alert'),
              content: SizedBox(
                width: 360,
                child: RadioGroup<_AlertOption>(
                  groupValue: selectedAlertOption,
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setDialogState(() {
                      selectedAlertOption = value;
                    });
                  },
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final option in _AlertOption.values)
                          RadioListTile<_AlertOption>(
                            key: ValueKey('default-alert-${option.name}'),
                            title: Text(option.label),
                            value: option,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Cancel'),
                ),
                TextButton(
                  key: const ValueKey('default-alert-done-button'),
                  onPressed: () {
                    Navigator.of(context).pop(selectedAlertOption);
                  },
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );

    if (defaultAlertOption == null) {
      return;
    }

    setState(() {
      _defaultAlertOption = defaultAlertOption;
    });
    widget.onDefaultAlertOptionChanged(defaultAlertOption);
  }
}

class _CalendarsBottomSheet extends StatefulWidget {
  const _CalendarsBottomSheet({
    required this.accounts,
    required this.enabledCalendarIds,
  });

  final List<_CalendarAccount> accounts;
  final Set<String> enabledCalendarIds;

  @override
  State<_CalendarsBottomSheet> createState() => _CalendarsBottomSheetState();
}

class _CalendarsBottomSheetState extends State<_CalendarsBottomSheet> {
  late final Set<String> _enabledCalendarIds;

  @override
  void initState() {
    super.initState();
    _enabledCalendarIds = Set<String>.of(widget.enabledCalendarIds);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Material(
          key: const ValueKey('calendars-bottom-sheet'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Calendars',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('calendars-done-button'),
                      onPressed: () {
                        Navigator.of(
                          context,
                        ).pop(Set<String>.of(_enabledCalendarIds));
                      },
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: widget.accounts.isEmpty
                    ? const Center(child: Text('No calendars available'))
                    : ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          for (final account in widget.accounts) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                              child: Text(
                                account.name,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            for (final calendar in account.calendars)
                              _CalendarSwitchRow(
                                calendar: calendar,
                                enabled: _enabledCalendarIds.contains(
                                  calendar.id,
                                ),
                                onChanged: (enabled) {
                                  setState(() {
                                    if (enabled) {
                                      _enabledCalendarIds.add(calendar.id);
                                    } else {
                                      _enabledCalendarIds.remove(calendar.id);
                                    }
                                  });
                                },
                              ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarSwitchRow extends StatelessWidget {
  const _CalendarSwitchRow({
    required this.calendar,
    required this.enabled,
    required this.onChanged,
  });

  final _AvailableCalendar calendar;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      key: ValueKey('calendar-row-${calendar.id}'),
      leading: _CalendarColorDot(color: calendar.color),
      title: Text(calendar.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Switch(
        key: ValueKey('calendar-switch-${calendar.id}'),
        value: enabled,
        onChanged: onChanged,
      ),
      onTap: () {
        onChanged(!enabled);
      },
    );
  }
}

class _CalendarColorDot extends StatelessWidget {
  const _CalendarColorDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 18,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

enum _WeekStartDay {
  monday('Monday'),
  sunday('Sunday');

  const _WeekStartDay(this.label);

  final String label;
}

enum _WeekLayout {
  columns('Two columns', 'Three days left, four days right'),
  rows('Rows', 'One full-width row per day');

  const _WeekLayout(this.label, this.description);

  final String label;
  final String description;
}

/// Settings > Margins: scales the week grid's paddings, margins and gaps.
enum _Margins {
  compact('Compact', 0.5),
  normal('Normal', 1),
  large('Large', 1.5);

  const _Margins(this.label, this.scale);

  final String label;
  final double scale;

  /// Grid padding and gaps between day cells: Large keeps them normal and
  /// only adds space inside the days.
  double get outerScale => scale < 1 ? scale : 1;
}

enum _TextSize {
  small('Small', 0.85),
  normal('Default', 1),
  large('Large', 1.15),
  extraLarge('Extra large', 1.3);

  const _TextSize(this.label, this.scale);

  final String label;
  final double scale;

  /// Combined with the system font size, capped so fixed day cells stay usable.
  static const minEffectiveScale = 0.8;
  static const maxEffectiveScale = 1.6;

  TextScaler applyTo(TextScaler system) {
    return TextScaler.linear(
      (system.scale(14) / 14 * scale).clamp(
        minEffectiveScale,
        maxEffectiveScale,
      ),
    );
  }
}

enum _ThemePreference {
  light('Light'),
  dark('Dark'),
  arctic('Arctic'),
  forestNight('Forest Night'),
  emberLight('Ember Light'),
  highContrast('High contrast'),
  noderunners('Noderunners');

  const _ThemePreference(this.label);

  final String label;

  ThemeData get themeData {
    if (this == _ThemePreference.highContrast) {
      // Monochrome at maximum contrast: white on black, no tinted surfaces.
      final colorScheme = ColorScheme.fromSeed(
        seedColor: Colors.white,
        brightness: Brightness.dark,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        contrastLevel: 1.0,
      ).copyWith(surface: Colors.black, onSurface: Colors.white);
      return ThemeData(colorScheme: colorScheme, useMaterial3: true);
    }

    final (seedColor, brightness) = switch (this) {
      _ThemePreference.light => (Colors.indigo, Brightness.light),
      _ThemePreference.dark => (Colors.indigo, Brightness.dark),
      _ThemePreference.arctic => (const Color(0xFF0284C7), Brightness.light),
      _ThemePreference.forestNight => (
        const Color(0xFF22C55E),
        Brightness.dark,
      ),
      _ThemePreference.emberLight => (
        const Color(0xFFDC2626),
        Brightness.light,
      ),
      _ThemePreference.noderunners => (
        const Color(0xFFFD6D00),
        Brightness.dark,
      ),
      _ThemePreference.highContrast => (Colors.white, Brightness.dark),
    };

    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );

    return ThemeData(colorScheme: colorScheme, useMaterial3: true);
  }
}

enum _AlertOption {
  none('None'),
  atTimeOfEvent('At time of event'),
  fiveMinutesBefore('5 minutes before'),
  tenMinutesBefore('10 minutes before'),
  fifteenMinutesBefore('15 minutes before'),
  thirtyMinutesBefore('30 minutes before'),
  oneHourBefore('1 hour before'),
  twoHoursBefore('2 hours before'),
  fourHoursBefore('4 hours before'),
  eightHoursBefore('8 hours before'),
  twelveHoursBefore('12 hours before'),
  oneDayBefore('1 day before'),
  twoDaysBefore('2 days before');

  const _AlertOption(this.label);

  final String label;
}

class _CalendarAccount {
  const _CalendarAccount({
    required this.name,
    required this.calendars,
    this.accountType,
  });

  final String name;
  final List<_AvailableCalendar> calendars;
  final String? accountType;
}

class _CalendarAccountBuilder {
  _CalendarAccountBuilder({required this.name, required this.accountType});

  final String name;
  final String accountType;
  final calendars = <_AvailableCalendar>[];
}

class _AvailableCalendar {
  const _AvailableCalendar({
    required this.id,
    required this.name,
    required this.color,
    this.defaultEnabled = false,
    this.writable = true,
  });

  final String id;
  final String name;
  final Color color;
  final bool defaultEnabled;

  /// False for read-only calendars (holidays, shared read-only, ...).
  final bool writable;
}

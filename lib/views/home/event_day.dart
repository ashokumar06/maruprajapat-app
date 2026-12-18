import 'dart:async';

import 'package:flutter/widgets.dart';

/// Keep event tabs and badges on the current local calendar day.
mixin EventDay<T extends StatefulWidget> on State<T> {
  late DateTime eventDay;
  late final AppLifecycleListener _listener;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    eventDay = _scheduleMidnight();
    _listener = AppLifecycleListener(onResume: _refreshDay);
  }

  DateTime _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), _refreshDay);
    return DateTime(now.year, now.month, now.day);
  }

  void _refreshDay() {
    final today = _scheduleMidnight();
    if (today != eventDay) {
      setState(() => eventDay = today);
    }
  }

  @override
  void dispose() {
    _listener.dispose();
    _midnight?.cancel();
    super.dispose();
  }
}

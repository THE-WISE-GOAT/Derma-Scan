import 'package:flutter/foundation.dart';

import '../models/scan_record.dart';

/// Tab index: 0 = Scan, 1 = Chat, 2 = History.
final ValueNotifier<int> selectedTab = ValueNotifier<int>(0);

/// The scan that the chat assistant talks about.
final ValueNotifier<ScanRecord?> activeScan = ValueNotifier<ScanRecord?>(null);

/// Bumped whenever scan history changes, so lists can refresh.
final ValueNotifier<int> scanRevision = ValueNotifier<int>(0);

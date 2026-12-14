import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Opens the local database file on Android, iOS and desktop.
QueryExecutor openConnection(String name) => driftDatabase(name: name);

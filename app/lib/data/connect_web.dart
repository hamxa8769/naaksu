import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Opens the local database in the browser.
///
/// Normally drift picks the best storage itself, which in Chrome means a
/// SharedWorker so several tabs share one database safely. Adding `?db=local`
/// to the address keeps the database inside the page instead. That is only
/// for testing in embedded browsers whose SharedWorkers cannot load files;
/// two tabs of the same profile must not be open together in that mode.
QueryExecutor openConnection(String name) {
  // Absolute URLs: workers would resolve relative ones against themselves.
  final sqlite = Uri.base.resolve('sqlite3.wasm');
  final worker = Uri.base.resolve('drift_worker.js');

  if (Uri.base.queryParameters['db'] != 'local') {
    return driftDatabase(name: name, web: DriftWebOptions(sqlite3Wasm: sqlite, driftWorker: worker));
  }
  return DatabaseConnection.delayed(Future(() async {
    final probe = await WasmDatabase.probe(sqlite3Uri: sqlite, driftWorkerUri: worker, databaseName: name);
    return probe.open(WasmStorageImplementation.unsafeIndexedDb, name);
  }));
}

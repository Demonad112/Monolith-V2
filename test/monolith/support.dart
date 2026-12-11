// SPDX-License-Identifier: AGPL-3.0-only
//
// Shared setup for overlay tests that need monolith.db: a fresh SQLite file in
// a temp folder, opened through sqflite_common_ffi.

import 'dart:io';

import 'package:openstrap_edge/monolith/db/monolith_db.dart';
import 'package:openstrap_edge/monolith/status.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Points [MonolithDb] at a new file under [dir]. Call from setUp.
void useTempMonolithDb(Directory dir) {
  sqfliteFfiInit();
  MonolithDb.debugFactory = databaseFactoryFfi;
  MonolithDb.debugPath = p.join(dir.path, 'monolith.db');
  MonolithStatus.instance.debugReset();
}

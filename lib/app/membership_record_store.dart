import 'dart:io';

import 'package:motion_account/motion_account.dart';

/// Skeleton: filled in by the next commit.
final class OstinatoMembershipRecordStore implements MotionMembershipStore {
  OstinatoMembershipRecordStore({required this.directory});

  final Directory directory;

  @override
  Future<MotionMembershipRecord?> read() async => null;

  @override
  Future<void> write(MotionMembershipRecord record) async {}

  @override
  Future<void> clear() async {}
}

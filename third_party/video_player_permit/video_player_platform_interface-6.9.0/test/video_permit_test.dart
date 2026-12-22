// O2-016-T1: tests of the local permit patch; this file does not exist upstream.

import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

const String _owner = '0123456789abcdef0123456789abcdef';
const String _lease = 'fedcba9876543210fedcba9876543210';

VideoPermit _permit({
  String ownerToken = _owner,
  int engineGeneration = 1,
  int contextGeneration = 0,
  String leaseId = _lease,
  int leaseGeneration = 1,
}) => VideoPermit(
  ownerToken: ownerToken,
  engineGeneration: engineGeneration,
  contextGeneration: contextGeneration,
  leaseId: leaseId,
  leaseGeneration: leaseGeneration,
);

/// Implements only the deprecated create, like an old platform package.
class _LegacyPlatform extends VideoPlayerPlatform {
  int creates = 0;

  @override
  Future<int?> create(DataSource dataSource) async => ++creates;
}

void main() {
  test('createWithOptions never falls back to create, which drops the permit', () async {
    final platform = _LegacyPlatform();

    await expectLater(
      platform.createWithOptions(
        VideoCreationOptions(
          dataSource: DataSource(sourceType: DataSourceType.file, uri: '/tmp/take.mp4'),
          viewType: VideoViewType.textureView,
          permit: _permit(),
        ),
      ),
      throwsStateError,
    );

    expect(platform.creates, 0);
  });

  test('a permit keeps its exact identity at the lowest valid generations', () {
    final permit = _permit();

    expect(permit.ownerToken, _owner);
    expect(permit.engineGeneration, 1);
    expect(permit.contextGeneration, 0);
    expect(permit.leaseId, _lease);
    expect(permit.leaseGeneration, 1);
  });

  final invalid = <String, VideoPermit Function()>{
    'short owner token': () => _permit(ownerToken: _owner.substring(1)),
    'long owner token': () => _permit(ownerToken: '${_owner}0'),
    'upper-case owner token': () => _permit(ownerToken: _owner.toUpperCase()),
    'empty lease ID': () => _permit(leaseId: ''),
    'lease ID with a line break': () => _permit(leaseId: '$_lease\n'),
    'engine generation 0': () => _permit(engineGeneration: 0),
    'context generation -1': () => _permit(contextGeneration: -1),
    'lease generation 0': () => _permit(leaseGeneration: 0),
  };
  invalid.forEach((String name, VideoPermit Function() create) {
    test('a permit with $name is refused', () {
      expect(create, throwsArgumentError);
    });
  });
}

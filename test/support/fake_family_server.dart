// A made-up `motion-family-plan` for OS-52, written from the server contract
// (Motion Core `docs/97-FAMILY-PLAN-CONTRACT.md`). Invented data only.
import 'dart:async';

import 'package:ostinato/app/family/family_plan.dart';

const ownerId = 'owner-account';
const memberId = 'member-account';
const newCode = '7K3M-QX9T-2HVB';

typedef FamilyReply = ({int status, Object? body});

class FakeFamilyServer {
  /// Who holds the family plan; null: nobody.
  String? planOwner = ownerId;
  bool? planActive = true;
  bool off = false;
  final join = <String, String>{};
  final ownSubscription = <String>{};

  /// seatId -> seat; `user` null is an open invitation.
  final seats = <String, ({String? user, String? code, String? label})>{};
  final requests = <Map<String, Object?>>[];

  /// The next action other than `status` is done, then answered with this.
  FamilyReply? afterChange;

  /// A change is done and the state cannot be read afterwards.
  bool statusLost = false;

  /// Holds every answer until completed.
  Completer<void>? hold;
  var _next = 0;

  FamilyPlanTransport as(String userId) => (body) async {
    requests.add(body);
    await hold?.future;
    return _answer(userId, body);
  };

  /// An invitation made on another phone.
  void seatFor(String? user, {String? label, String code = newCode}) =>
      seats['seat-${++_next}'] = (
        user: user,
        code: user == null ? code : null,
        label: label,
      );

  FamilyReply _error(int status, String code) =>
      (status: status, body: {'error': code});

  FamilyReply _answer(String userId, Map<String, Object?> body) {
    if (off) return _error(503, 'family_off');
    if (body['expectedUserId'] != userId) {
      return _error(409, 'account_changed');
    }
    final action = body['action'];
    final mine = [
      for (final entry in seats.entries)
        if (entry.value.user == userId) entry.key,
    ];
    final allowed = join[userId] ?? 'allowed';
    Object? invite;
    if (action == 'invite' || action == 'join') {
      if (allowed != 'allowed') return _error(403, allowed);
    }
    switch (action) {
      case 'invite':
        if (planOwner != userId || planActive == false) {
          return _error(403, 'no_family_plan');
        }
        if (seats.length >= 3) return _error(409, 'places_full');
        seatFor(null, label: body['label'] as String?);
        invite = {
          'seatId': 'seat-$_next',
          'code': newCode,
          'expiresAt': '2027-01-10T09:00:00.000Z',
        };
      case 'join':
        if (mine.isNotEmpty) return _error(409, 'already_member');
        final found = seats.entries.where((e) => e.value.code == body['code']);
        if (found.isEmpty) return _error(404, 'invite_not_found');
        if (planActive != true) return _error(409, 'plan_inactive');
        seats[found.first.key] = (
          user: userId,
          code: null,
          label: found.first.value.label,
        );
      case 'remove':
        seats.remove(body['seatId']);
      case 'leave':
        mine.forEach(seats.remove);
    }
    if (action != 'status') {
      final reply = afterChange;
      afterChange = null;
      if (reply != null) return reply;
      if (statusLost) {
        statusLost = false;
        return (status: 200, body: {'status': null, 'invite': ?invite});
      }
    }
    return (status: 200, body: {'status': _status(userId), 'invite': ?invite});
  }

  Map<String, Object?> _status(String userId) {
    final owner = planOwner == userId;
    return {
      'plan': !owner
          ? null
          : {
              'active': planActive,
              'validUntil': planActive == true
                  ? '2027-02-01T10:00:00.000Z'
                  : null,
              'places': 3,
              'members': [
                for (final entry in seats.entries)
                  {
                    'seatId': entry.key,
                    'state': entry.value.user == null ? 'invited' : 'joined',
                    'label': entry.value.label,
                    'joinedAt': entry.value.user == null
                        ? null
                        : '2027-01-03T09:00:00.000Z',
                    'inviteExpiresAt': entry.value.user == null
                        ? '2027-01-10T09:00:00.000Z'
                        : null,
                  },
              ],
            },
      'membership': seats.values.any((s) => s.user == userId)
          ? {'active': planActive, 'joinedAt': '2027-01-03T09:00:00.000Z'}
          : null,
      'join': join[userId] ?? 'allowed',
      'ownSubscription': ownSubscription.contains(userId),
      'aFieldFromLater': true,
    };
  }
}

/// The family plan as the server contract describes it (Motion Core
/// `docs/97-FAMILY-PLAN-CONTRACT.md`): one request, one whole new state.
/// The app only asks through a [FamilyPlanTransport]; this build carries none.
library;

/// One call of `motion-family-plan`: the JSON body in, the HTTP status and the
/// decoded body out. A throw counts as the server not being reachable.
typedef FamilyPlanTransport =
    Future<({int status, Object? body})> Function(Map<String, Object?> body);

/// Why a call did not answer 200, one value per `error` of the contract.
enum FamilyError {
  unauthorized,
  off,
  unavailable,
  rateLimited,
  accountChanged,
  ageRequired,
  restricted,
  noPlan,
  placesFull,
  alreadyMember,
  ownerCannotJoin,
  inviteNotFound,
  planInactive,
  storeUnavailable,
}

const Map<String, FamilyError> _errors = {
  'unauthorized': FamilyError.unauthorized,
  'family_off': FamilyError.off,
  'server_unavailable': FamilyError.unavailable,
  'rate_limited': FamilyError.rateLimited,
  'account_changed': FamilyError.accountChanged,
  'age_required': FamilyError.ageRequired,
  'account_restricted': FamilyError.restricted,
  'no_family_plan': FamilyError.noPlan,
  'places_full': FamilyError.placesFull,
  'already_member': FamilyError.alreadyMember,
  'owner_cannot_join': FamilyError.ownerCannotJoin,
  'invite_not_found': FamilyError.inviteNotFound,
  'plan_inactive': FamilyError.planInactive,
  'store_unavailable': FamilyError.storeUnavailable,
  'store_not_configured': FamilyError.storeUnavailable,
};

/// May this account join or invite.
enum FamilyJoin { allowed, ageRequired, restricted }

/// A taken place beside the owner: a member, or an open invitation.
final class FamilySeat {
  const FamilySeat({
    required this.id,
    required this.joined,
    this.label,
    this.joinedAt,
    this.inviteExpiresAt,
  });

  final String id;
  final bool joined;

  /// The owner's own note; the server gives it to nobody else.
  final String? label;
  final DateTime? joinedAt;
  final DateTime? inviteExpiresAt;
}

final class FamilyStatus {
  const FamilyStatus({
    required this.join,
    required this.ownSubscription,
    this.plan,
    this.membership,
  });

  /// Null when this account owns no family plan and no places.
  final ({
    bool? active,
    DateTime? validUntil,
    int places,
    List<FamilySeat> members,
  })?
  plan;

  /// This account's place in somebody else's plan. `active` null: the store
  /// could not be asked.
  final ({bool? active})? membership;
  final FamilyJoin join;
  final bool ownSubscription;
}

/// An invitation code, given once.
final class FamilyInvite {
  const FamilyInvite({required this.code, required this.expiresAt});

  final String code;
  final DateTime? expiresAt;
}

/// What one call gave. Without [error] a `status` call always has a
/// [status]; a change may be done and still have none.
typedef FamilyAnswer = ({
  FamilyError? error,
  FamilyStatus? status,
  FamilyInvite? invite,
});

/// The five actions for one account. Nothing is repeated here: an `invite`
/// sent twice would take two places.
final class FamilyPlanClient {
  const FamilyPlanClient({
    required this.transport,
    required this.userId,
    this.timeout = const Duration(seconds: 20),
  });

  final FamilyPlanTransport transport;

  /// The account the app believes is signed in; the server only refuses on it.
  final String userId;
  final Duration timeout;

  Future<FamilyAnswer> status() => _send('status', const {});

  Future<FamilyAnswer> invite(String label) =>
      _send('invite', {if (label.trim().isNotEmpty) 'label': label.trim()});

  Future<FamilyAnswer> join(String code) =>
      _send('join', {'code': code.trim()});

  Future<FamilyAnswer> remove(String seatId) =>
      _send('remove', {'seatId': seatId});

  Future<FamilyAnswer> leave() => _send('leave', const {});

  Future<FamilyAnswer> _send(String action, Map<String, Object?> extra) async {
    const unavailable = (
      error: FamilyError.unavailable,
      status: null,
      invite: null,
    );
    try {
      final reply = await transport({
        'action': action,
        'appId': 'ostinato',
        'expectedUserId': userId,
        ...extra,
      }).timeout(timeout);
      final body = reply.body;
      if (reply.status != 200) {
        final code = body is Map ? body['error'] : null;
        return (
          error: _errors[code] ?? FamilyError.unavailable,
          status: null,
          invite: null,
        );
      }
      if (body is! Map) return unavailable;
      final status = _status(body['status']);
      if (action == 'status' && status == null) return unavailable;
      return (error: null, status: status, invite: _invite(body['invite']));
    } on Object {
      return unavailable;
    }
  }

  static DateTime? _time(Object? raw) =>
      raw is String ? DateTime.tryParse(raw) : null;

  static FamilyInvite? _invite(Object? raw) {
    if (raw is! Map || raw['code'] is! String) return null;
    return FamilyInvite(
      code: raw['code'] as String,
      expiresAt: _time(raw['expiresAt']),
    );
  }

  /// Unknown fields are ignored; a missing or misshapen known one throws.
  static FamilyStatus? _status(Object? raw) {
    if (raw == null) return null;
    final map = raw as Map;
    final plan = map['plan'] as Map?;
    final membership = map['membership'] as Map?;
    return FamilyStatus(
      plan: plan == null
          ? null
          : (
              active: plan['active'] as bool?,
              validUntil: _time(plan['validUntil']),
              places: plan['places'] as int,
              members: [
                for (final seat in (plan['members'] as List).cast<Map>())
                  FamilySeat(
                    id: seat['seatId'] as String,
                    joined: seat['state'] == 'joined',
                    label: seat['label'] as String?,
                    joinedAt: _time(seat['joinedAt']),
                    inviteExpiresAt: _time(seat['inviteExpiresAt']),
                  ),
              ],
            ),
      membership: membership == null
          ? null
          : (active: membership['active'] as bool?),
      join: switch (map['join']) {
        'allowed' => FamilyJoin.allowed,
        'age_required' => FamilyJoin.ageRequired,
        // An answer this build does not know offers nothing.
        _ => FamilyJoin.restricted,
      },
      ownSubscription: map['ownSubscription'] == true,
    );
  }
}

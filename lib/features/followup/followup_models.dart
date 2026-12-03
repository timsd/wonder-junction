import 'package:flutter/foundation.dart';

enum FollowupOption {
  baptism('baptism', "I'd like to be baptized"),
  talkFirst('talk_first', "I'd like to talk with someone first"),
  questions('questions', 'I have questions'),
  notYet('not_yet', 'Not yet, keep walking with me');

  const FollowupOption(this.id, this.label);
  final String id;
  final String label;

  static FollowupOption fromId(String? id) {
    return FollowupOption.values.firstWhere(
      (o) => o.id == id,
      orElse: () => FollowupOption.talkFirst,
    );
  }
}

enum FollowupStatus {
  newRequest('new'),
  contacted('contacted'),
  connected('connected'),
  baptized('baptized'),
  closed('closed'),
  withdrawn('withdrawn');

  const FollowupStatus(this.id);
  final String id;

  static FollowupStatus fromId(String? id) {
    return FollowupStatus.values.firstWhere(
      (s) => s.id == id,
      orElse: () => FollowupStatus.newRequest,
    );
  }
}

/// Explicit-consent follow-up request (`references/followup-and-consent.md` §3).
///
/// Omits `lane` by default to protect inferred belief privacy.
@immutable
class FollowupRequest {
  const FollowupRequest({
    this.firstName,
    this.email,
    this.phone,
    required this.country,
    this.city,
    required this.language,
    required this.preferredContact,
    required this.option,
    this.note,
    required this.consentAccepted,
    required this.consentAt,
    this.consentTextVersion = 'v1.0',
    this.appVersion = '1.0.0+1',
    required this.stageId,
  });

  final String? firstName;
  final String? email;
  final String? phone;
  final String country;
  final String? city;
  final String language;
  final String preferredContact;
  final FollowupOption option;
  final String? note;
  final bool consentAccepted;
  final DateTime consentAt;
  final String consentTextVersion;
  final String appVersion;
  final String stageId;

  bool get hasContactDetail =>
      (email?.trim().isNotEmpty ?? false) ||
      (phone?.trim().isNotEmpty ?? false);

  bool get isValid =>
      consentAccepted && hasContactDetail && country.trim().isNotEmpty;

  Map<String, dynamic> toPayload({DateTime? createdAt, String? userId}) {
    final now = (createdAt ?? DateTime.now().toUtc()).toIso8601String();
    return {
      'createdAt': now,
      'updatedAt': now,
      'consentAt': consentAt.toUtc().toIso8601String(),
      'consentTextVersion': consentTextVersion,
      if (firstName != null && firstName!.trim().isNotEmpty)
        'firstName': firstName!.trim(),
      if (email != null && email!.trim().isNotEmpty) 'email': email!.trim(),
      if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
      'country': country.trim(),
      if (city != null && city!.trim().isNotEmpty) 'city': city!.trim(),
      'language': language.trim(),
      'preferredContact': preferredContact,
      'option': option.id,
      if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      'appVersion': appVersion,
      'stageId': stageId,
      'status': FollowupStatus.newRequest.id,
      'userId': ?userId,
    };
  }
}

@immutable
class FollowupReceipt {
  const FollowupReceipt({
    required this.requestId,
    required this.option,
    required this.status,
    required this.submittedAt,
    this.pendingSync = false,
  });

  final String requestId;
  final FollowupOption option;
  final FollowupStatus status;
  final DateTime submittedAt;
  final bool pendingSync;

  Map<String, dynamic> toJson() => {
        'requestId': requestId,
        'option': option.id,
        'status': status.id,
        'submittedAt': submittedAt.toIso8601String(),
        'pendingSync': pendingSync,
      };

  factory FollowupReceipt.fromJson(Map<String, dynamic> json) {
    return FollowupReceipt(
      requestId: json['requestId'] as String,
      option: FollowupOption.fromId(json['option'] as String?),
      status: FollowupStatus.fromId(json['status'] as String?),
      submittedAt:
          DateTime.tryParse(json['submittedAt'] as String? ?? '') ??
              DateTime.now().toUtc(),
      pendingSync: json['pendingSync'] as bool? ?? false,
    );
  }
}

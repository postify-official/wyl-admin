import 'package:cloud_firestore/cloud_firestore.dart';

/// One message of a ride chat (`ride_chats/{rideId}/messages/{id}`), read-only
/// for admins reviewing a dispute.
class ChatLine {
  const ChatLine({
    required this.id,
    required this.role,
    required this.text,
    required this.isVoice,
    required this.voiceMs,
    this.createdAt,
  });

  final String id;

  /// `passenger` or `driver`.
  final String role;
  final String text;
  final bool isVoice;
  final int voiceMs;
  final DateTime? createdAt;

  factory ChatLine.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data();
    final ts = m['createdAt'];
    final audio = m['audio'];
    return ChatLine(
      id: doc.id,
      role: m['senderRole'] as String? ?? '',
      text: m['text'] as String? ?? '',
      isVoice: audio is Blob && audio.bytes.isNotEmpty,
      voiceMs: m['audioMs'] is num ? (m['audioMs'] as num).toInt() : 0,
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}

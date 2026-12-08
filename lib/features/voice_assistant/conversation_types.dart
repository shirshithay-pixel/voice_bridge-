// ignore_for_file: dangling_library_doc_comments
/// Conversation types for the voice assistant state machine

/// Voice Assistant Context - immutable data passed between states
class VoiceAssistantContext {
  final String recipientName;
  final String recipientEmail;
  final String subject;
  final String messageBody;
  final bool isRecipientConfirmed;
  final bool isSubjectConfirmed;
  final bool isMessageConfirmed;
  final int wordCount;
  final List<String> messageSegments;

  const VoiceAssistantContext({
    this.recipientName = '',
    this.recipientEmail = '',
    this.subject = '',
    this.messageBody = '',
    this.isRecipientConfirmed = false,
    this.isSubjectConfirmed = false,
    this.isMessageConfirmed = false,
    this.wordCount = 0,
    this.messageSegments = const [],
  });

  /// Create a copy of this context with updated values
  VoiceAssistantContext copyWith({
    String? recipientName,
    String? recipientEmail,
    String? subject,
    String? messageBody,
    bool? isRecipientConfirmed,
    bool? isSubjectConfirmed,
    bool? isMessageConfirmed,
    int? wordCount,
    List<String>? messageSegments,
  }) {
    return VoiceAssistantContext(
      recipientName: recipientName ?? this.recipientName,
      recipientEmail: recipientEmail ?? this.recipientEmail,
      subject: subject ?? this.subject,
      messageBody: messageBody ?? this.messageBody,
      isRecipientConfirmed: isRecipientConfirmed ?? this.isRecipientConfirmed,
      isSubjectConfirmed: isSubjectConfirmed ?? this.isSubjectConfirmed,
      isMessageConfirmed: isMessageConfirmed ?? this.isMessageConfirmed,
      wordCount: wordCount ?? this.wordCount,
      messageSegments: messageSegments ?? this.messageSegments,
    );
  }

  /// Check if email is complete and ready to send
  bool get isComplete =>
      recipientEmail.isNotEmpty &&
      subject.isNotEmpty &&
      messageBody.isNotEmpty;
}
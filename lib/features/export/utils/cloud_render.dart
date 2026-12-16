// Cloud render job stub — queues locally, falls back to on-device export.

/// Job lifecycle for a remote render request.
enum CloudRenderStatus {
  idle,
  queued,
  uploading,
  rendering,
  ready,
  failed,
}

/// In-memory cloud render ticket (swap for Functions later).
class CloudRenderTicket {
  const CloudRenderTicket({
    required this.id,
    required this.projectId,
    required this.status,
    this.progress = 0,
    this.message,
    this.outputUrl,
  });

  final String id;
  final String projectId;
  final CloudRenderStatus status;
  final double progress;
  final String? message;
  final String? outputUrl;

  CloudRenderTicket copyWith({
    CloudRenderStatus? status,
    double? progress,
    String? message,
    String? outputUrl,
  }) {
    return CloudRenderTicket(
      id: id,
      projectId: projectId,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      message: message ?? this.message,
      outputUrl: outputUrl ?? this.outputUrl,
    );
  }
}

/// Local stub queue — always reports "use device export" until a backend lands.
class CloudRenderClient {
  CloudRenderClient._();

  static final Map<String, CloudRenderTicket> _jobs = {};

  /// Creates a queued ticket (does not upload media yet).
  static CloudRenderTicket enqueue({required String projectId}) {
    final id = 'cr_${DateTime.now().microsecondsSinceEpoch}';
    final ticket = CloudRenderTicket(
      id: id,
      projectId: projectId,
      status: CloudRenderStatus.queued,
      progress: 0.05,
      message: 'Cloud render queued — falling back to on-device export.',
    );
    _jobs[id] = ticket;
    return ticket;
  }

  static CloudRenderTicket? get(String id) => _jobs[id];

  /// Marks the job failed so the UI can continue with local FFmpeg.
  static CloudRenderTicket failToLocal(String id) {
    final current = _jobs[id];
    if (current == null) {
      return CloudRenderTicket(
        id: id,
        projectId: '',
        status: CloudRenderStatus.failed,
        message: 'Cloud unavailable — exporting on device.',
      );
    }
    final next = current.copyWith(
      status: CloudRenderStatus.failed,
      progress: 1,
      message: 'Cloud unavailable — exporting on device.',
    );
    _jobs[id] = next;
    return next;
  }
}

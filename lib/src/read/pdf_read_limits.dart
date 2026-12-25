/// How much a read may take in, to guard against files made to exhaust the
/// program that opens them.
final class PdfReadLimits {
  /// Throws an [ArgumentError] for a limit below 1.
  PdfReadLimits({
    this.maxFileBytes = 256 * 1024 * 1024,
    this.maxUnpackedBytes = 256 * 1024 * 1024,
    this.maxPages = 100000,
    this.maxObjects = 5000000,
  }) {
    for (final (value, name) in <(int, String)>[
      (maxFileBytes, 'maxFileBytes'),
      (maxUnpackedBytes, 'maxUnpackedBytes'),
      (maxPages, 'maxPages'),
      (maxObjects, 'maxObjects'),
    ]) {
      if (value < 1) throw ArgumentError.value(value, name, 'at least 1');
    }
  }

  final int maxFileBytes;

  /// The total of all that is unpacked in one read.
  final int maxUnpackedBytes;
  final int maxPages;
  final int maxObjects;
}

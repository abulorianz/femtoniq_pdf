/// Why a file could not be read. The names are fixed: compare them, and show
/// your own message for each.
enum PdfReadError {
  /// Not a PDF file.
  notPdf,

  /// A PDF file that is cut short or broken inside.
  damaged,

  /// A valid file that uses something this version does not read.
  unsupported,

  /// The file is locked with a password.
  passwordNeeded,

  /// More than the limits of the read allow.
  tooLarge,
}

/// The outcome of a read. A damaged or hostile file never throws; it gives a
/// [PdfReadFailure].
sealed class PdfReadResult<T> {
  const PdfReadResult();
}

final class PdfReadSuccess<T> extends PdfReadResult<T> {
  const PdfReadSuccess(this.value);

  final T value;
}

final class PdfReadFailure<T> extends PdfReadResult<T> {
  const PdfReadFailure(this.error, this.detail);

  final PdfReadError error;

  /// A short English note for logs. Not stable between versions.
  final String detail;

  @override
  String toString() => 'PdfReadFailure(${error.name}): $detail';
}

/// Carries a failure up to where the result is made. Never leaves the reader.
final class ReadStopped implements Exception {
  const ReadStopped(this.error, this.detail);

  const ReadStopped.damaged(this.detail) : error = PdfReadError.damaged;

  const ReadStopped.unsupported(this.detail) : error = PdfReadError.unsupported;

  final PdfReadError error;
  final String detail;
}

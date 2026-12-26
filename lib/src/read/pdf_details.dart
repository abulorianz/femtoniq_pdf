import '../objects/pdf_object.dart';
import 'pdf_file_reader.dart';
import 'pdf_text_string.dart';

/// What a file says of itself. Whatever it leaves out is `null`.
final class PdfFileDetails {
  const PdfFileDetails({
    this.title,
    this.author,
    this.subject,
    this.keywords,
    this.creator,
    this.producer,
    this.created,
    this.changed,
  });

  factory PdfFileDetails.of(PdfFileReader file) {
    final information = file.resolve(file.trailer['Info']);
    if (information is! PdfDictionary) return const PdfFileDetails();
    String? text(String key) => switch (file.resolve(information[key])) {
      PdfString(:final bytes) => decodePdfText(bytes),
      _ => null,
    };
    return PdfFileDetails(
      title: text('Title'),
      author: text('Author'),
      subject: text('Subject'),
      keywords: text('Keywords'),
      creator: text('Creator'),
      producer: text('Producer'),
      created: _dateOf(text('CreationDate')),
      changed: _dateOf(text('ModDate')),
    );
  }

  final String? title;
  final String? author;
  final String? subject;
  final String? keywords;

  /// The program that the document was typed in.
  final String? creator;

  /// The program that made the PDF file of it.
  final String? producer;

  /// In UTC.
  final DateTime? created;
  final DateTime? changed;

  static final RegExp _date = RegExp(
    '^(?:D:)?([0-9]{4})([0-9]{2})?([0-9]{2})?([0-9]{2})?([0-9]{2})?([0-9]{2})?'
    "(?:([-+Z])(?:([0-9]{2})'?([0-9]{2})?)?)?",
  );

  /// `D:20261226093000+03'00'`.
  static DateTime? _dateOf(String? text) {
    final match = text == null ? null : _date.firstMatch(text.trim());
    if (match == null) return null;
    int part(int i, int otherwise) =>
        match[i] == null ? otherwise : int.parse(match[i]!);
    final (month, day) = (part(2, 1), part(3, 1));
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final away = Duration(hours: part(8, 0), minutes: part(9, 0));
    final local = DateTime.utc(
      part(1, 0),
      month,
      day,
      part(4, 0),
      part(5, 0),
      part(6, 0),
    );
    return match[7] == '-' ? local.add(away) : local.subtract(away);
  }
}

/// The old name of [PdfFileDetails].
@Deprecated('Use PdfFileDetails. This goes away in 1.0.0.')
typedef PdfDetails = PdfFileDetails;

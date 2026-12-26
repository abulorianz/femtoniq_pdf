import '../read/pdf_read_result.dart';
import 'pdf_edit_loss.dart';

/// What a new file lacks of those it was made from.
final class PdfEditResult {
  const PdfEditResult({required this.losses, required this.repairs});

  /// Empty when all was kept. **Show these to the person**, above all a
  /// signature that is lost.
  final Set<PdfEditLoss> losses;

  /// What had to be mended in the files that were read. **When it is not empty,
  /// something may be missing or changed in the new file too.**
  final Set<PdfRepair> repairs;
}

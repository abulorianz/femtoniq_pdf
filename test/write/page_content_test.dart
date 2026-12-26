import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/write/font_set.dart';
import 'package:femtoniq_pdf/src/write/image_set.dart';
import 'package:femtoniq_pdf/src/write/opacity_set.dart';
import 'package:femtoniq_pdf/src/write/page_content.dart';
import 'package:femtoniq_pdf/src/write/pdf_file_writer.dart';
import 'package:test/test.dart';

void main() {
  PageContent newContent() =>
      PageContent(FontSet(), ImageSet(PdfFileWriter(PdfBytes())), OpacitySet());

  test('the grounds of a page are below its lines, whenever they come', () {
    final content = newContent()
      ..fillGround(0, 10, 50, 10, 0xFF0000)
      ..fill(0, 10, 50, 1, 0x0000FF)
      ..fillGround(0, 0, 50, 10, 0xFF0000)
      ..fill(0, 0, 50, 1, 0x0000FF);
    expect('$content', '''
q
1 0 0 rg
0 10 50 10 re f
0 0 50 10 re f
Q
0 0 1 rg
0 10 50 1 re f
0 0 50 1 re f
''');
  });

  test('a page without grounds has only what is on it', () {
    expect('${newContent()..fill(0, 0, 50, 1, 0)}', '0 0 50 1 re f\n');
  });
}

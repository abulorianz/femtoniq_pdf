import 'package:femtoniq_pdf/reader.dart';
import 'package:test/test.dart';

void main() {
  test('a page that an app makes up has the tables it is given', () {
    const table = PdfFoundTable(
      rows: <PdfFoundRow>[],
      columnCount: 2,
      isRightToLeft: true,
    );
    final page = PdfPage(
      text: const PdfPageText(
        width: 100,
        height: 50,
        lines: <PdfTextLine>[],
        unreadable: <PdfUnreadable>[],
      ),
      pictures: const <PdfPagePicture>[],
      isScanned: false,
      tables: const <PdfFoundTable>[table],
    );
    expect(page.tables.single, same(table));
    expect((page.width, page.height), (100, 50));
  });
}

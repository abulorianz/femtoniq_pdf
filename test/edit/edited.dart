import 'dart:convert' show latin1;
import 'dart:typed_data';

import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart' show PdfBytes;
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/objects/pdf_object.dart';
import 'package:femtoniq_pdf/src/read/page_tree.dart';
import 'package:femtoniq_pdf/src/read/pdf_file.dart' show partsOfFile;
import 'package:femtoniq_pdf/src/read/pdf_file_reader.dart';
import 'package:test/test.dart' show fail;

PdfFile openFile(Uint8List bytes, {String? password}) =>
    switch (openPdf(bytes, password: password)) {
      PdfReadSuccess(:final value) => value,
      final failure => fail('$failure'),
    };

/// A new file, read again.
final class Edited {
  factory Edited(PdfEditor editor) {
    final bytes = PdfBytes();
    final result = editor.write(bytes);
    return Edited._(result, bytes.takeBytes());
  }

  Edited._(this.result, this.bytes) : file = openFile(bytes);

  final PdfEditResult result;
  final Uint8List bytes;
  final PdfFile file;

  PdfFileReader get reader => partsOfFile(file).reader;
  List<PageNode> get pages => partsOfFile(file).pages;
  PdfDictionary get catalog => reader.dictionary(reader.trailer['Root']);

  /// The commands of a page.
  String commandsOf(int index) => latin1.decode(pages[index].readContent());

  /// The text of each page.
  List<String> get texts => <String>[
    for (var i = 0; i < file.pageCount; i++) pageAt(i).text.text.trim(),
  ];

  PdfPage pageAt(int index) => switch (file.readPage(index)) {
    PdfReadSuccess(:final value) => value,
    final failure => fail('$failure'),
  };

  /// The notes of a page.
  List<PdfDictionary> notesOf(int index) => <PdfDictionary>[
    if (pages[index].dictionary['Annots'] case final list?)
      for (final note in reader.array(list)) reader.dictionary(note),
  ];

  /// The index of the page that [entry] leads to.
  int pageOf(PdfDictionary entry) {
    final first = reader.array(entry['Dest']).first as PdfReference;
    return pages.indexWhere((page) => page.number == first.number);
  }
}

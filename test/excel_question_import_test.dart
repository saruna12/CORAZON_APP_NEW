import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:corazon_clean/excel_question_import.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Excel question import', () {
    test('reads shared and inline strings without requiring styles.xml', () {
      final questions = ExcelQuestionImportService.parsePretest(
        _pretestWorkbookWithoutStyles(),
      );

      expect(questions, hasLength(1));
      expect(
        questions.single.fields,
        containsPair('pertanyaan', 'Soal contoh dari worksheet'),
      );
      expect(
        questions.single.fields['opsi'],
        ['Pilihan A', 'Pilihan B', 'Pilihan C', 'Pilihan D'],
      );
      expect(questions.single.fields['jawaban_benar'], 1);
      expect(questions.single.fields['jenis_soal'], 'pretest');
    });

    test('templates parse to the Firestore schema used by the app', () async {
      final pretestBytes = await _loadAssetBytes(
        'assets/templates/Template_Pretest_CORAZON.xlsx',
      );
      final posttestBytes = await _loadAssetBytes(
        'assets/templates/Template_Posttest_CORAZON.xlsx',
      );

      final pretest = ExcelQuestionImportService.parsePretest(pretestBytes);
      final posttest = ExcelQuestionImportService.parsePosttest(posttestBytes);

      expect(pretest.single.fields['opsi'], hasLength(4));
      expect(pretest.single.fields['jawaban_benar'], 0);
      expect(pretest.single.fields['jenis_soal'], 'pretest');
      expect(posttest.single.fields['tipe'], 'essay');
      expect(posttest.single.fields.containsKey('bobot'), isFalse);

      final posttestArchive = ZipDecoder().decodeBytes(posttestBytes);
      final worksheet = posttestArchive.findFile('xl/worksheets/sheet1.xml');
      expect(worksheet, isNotNull);
      final worksheetXml =
          XmlDocument.parse(utf8.decode(worksheet!.content as List<int>));
      final headerRow =
          worksheetXml.findAllElements('row', namespace: '*').first;
      expect(headerRow.findElements('c', namespace: '*'), hasLength(2));
    });

    test('ignores a legacy Posttest weight column', () {
      final questions = ExcelQuestionImportService.parsePosttest(
        _legacyPosttestWorkbookWithWeight(),
      );

      expect(questions, hasLength(1));
      expect(questions.single.question, 'Soal Posttest lama');
      expect(questions.single.fields['tipe'], 'essay');
      expect(questions.single.fields.containsKey('bobot'), isFalse);
    });

    test('rejects invalid keys and duplicate questions before saving', () {
      final header = [
        'No',
        'Pertanyaan',
        'Opsi A',
        'Opsi B',
        'Opsi C',
        'Opsi D',
        'Kunci Jawaban',
      ];

      expect(
        () => ExcelQuestionImportService.parsePretestRows([
          header,
          [1, 'Pertanyaan', 'A', 'B', 'C', 'D', 'E'],
        ]),
        throwsA(
          isA<ExcelQuestionImportException>().having(
            (error) => error.message,
            'message',
            contains('Kunci jawaban'),
          ),
        ),
      );

      expect(
        () => ExcelQuestionImportService.parsePretestRows([
          header,
          [1, 'Pertanyaan sama', 'A', 'B', 'C', 'D', 'A'],
          [2, '  PERTANYAAN   SAMA ', 'A', 'B', 'C', 'D', 'B'],
        ]),
        throwsA(
          isA<ExcelQuestionImportException>().having(
            (error) => error.message,
            'message',
            contains('duplikat'),
          ),
        ),
      );
    });

    test('rejects a workbook with an unexpected header', () {
      expect(
        () => ExcelQuestionImportService.parsePretestRows([
          ['Pertanyaan', 'Opsi A', 'Opsi B'],
          [1, 'Soal', 'A'],
        ]),
        throwsA(
          isA<ExcelQuestionImportException>().having(
            (error) => error.message,
            'message',
            contains('Header Pretest'),
          ),
        ),
      );
    });
  });
}

Future<Uint8List> _loadAssetBytes(String path) async {
  final data = await rootBundle.load(path);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

Uint8List _pretestWorkbookWithoutStyles() {
  const mainNamespace =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const relationshipNamespace =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const packageRelationshipNamespace =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  final archive = Archive();

  void addXml(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  addXml(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>',
  );
  addXml(
    'xl/workbook.xml',
    '<workbook xmlns="$mainNamespace" xmlns:r="$relationshipNamespace">'
        '<sheets><sheet name="Soal" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>',
  );
  addXml(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$packageRelationshipNamespace">'
        '<Relationship Id="rId1" Type="$relationshipNamespace/worksheet" '
        'Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="$relationshipNamespace/sharedStrings" '
        'Target="sharedStrings.xml"/>'
        '</Relationships>',
  );
  addXml(
    'xl/sharedStrings.xml',
    '<sst xmlns="$mainNamespace">'
        '<si><t>No</t></si><si><t>Pertanyaan</t></si>'
        '<si><t>Opsi A</t></si><si><t>Opsi B</t></si>'
        '<si><t>Opsi C</t></si><si><t>Opsi D</t></si>'
        '<si><t>Kunci Jawaban</t></si></sst>',
  );
  addXml(
    'xl/worksheets/sheet1.xml',
    '<worksheet xmlns="$mainNamespace"><sheetData>'
        '<row r="1">'
        '<c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c>'
        '<c r="C1" t="s"><v>2</v></c><c r="D1" t="s"><v>3</v></c>'
        '<c r="E1" t="s"><v>4</v></c><c r="F1" t="s"><v>5</v></c>'
        '<c r="G1" t="s"><v>6</v></c></row>'
        '<row r="2"><c r="A2"><v>1</v></c>'
        '<c r="B2" t="inlineStr"><is><t>Soal contoh dari worksheet</t></is></c>'
        '<c r="C2" t="inlineStr"><is><t>Pilihan A</t></is></c>'
        '<c r="D2" t="inlineStr"><is><t>Pilihan B</t></is></c>'
        '<c r="E2" t="inlineStr"><is><t>Pilihan C</t></is></c>'
        '<c r="F2" t="inlineStr"><is><t>Pilihan D</t></is></c>'
        '<c r="G2" t="inlineStr"><is><t>B</t></is></c></row>'
        '</sheetData></worksheet>',
  );
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

Uint8List _legacyPosttestWorkbookWithWeight() {
  const mainNamespace =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const relationshipNamespace =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const packageRelationshipNamespace =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  final archive = Archive();

  void addXml(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  addXml(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>',
  );
  addXml(
    'xl/workbook.xml',
    '<workbook xmlns="$mainNamespace" xmlns:r="$relationshipNamespace">'
        '<sheets><sheet name="Soal" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>',
  );
  addXml(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$packageRelationshipNamespace">'
        '<Relationship Id="rId1" Type="$relationshipNamespace/worksheet" '
        'Target="worksheets/sheet1.xml"/>'
        '</Relationships>',
  );
  addXml(
    'xl/worksheets/sheet1.xml',
    '<worksheet xmlns="$mainNamespace"><sheetData>'
        '<row r="1">'
        '<c r="A1" t="inlineStr"><is><t>No</t></is></c>'
        '<c r="B1" t="inlineStr"><is><t>Pertanyaan Esai</t></is></c>'
        '<c r="C1" t="inlineStr"><is><t>Bobot Nilai</t></is></c>'
        '</row>'
        '<row r="2"><c r="A2"><v>1</v></c>'
        '<c r="B2" t="inlineStr"><is><t>Soal Posttest lama</t></is></c>'
        '<c r="C2" t="inlineStr"><is><t>bobot lama</t></is></c></row>'
        '</sheetData></worksheet>',
  );
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

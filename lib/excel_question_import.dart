import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:xml/xml.dart';

class ExcelQuestionImportException implements Exception {
  const ExcelQuestionImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ImportedExcelQuestion {
  const ImportedExcelQuestion({
    required this.rowNumber,
    required this.question,
    required this.fields,
  });

  final int rowNumber;
  final String question;
  final Map<String, dynamic> fields;

  String get normalizedQuestion =>
      question.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

class ExcelQuestionImportService {
  static const int maximumQuestions = 500;
  static const String _officeRelationshipNamespace =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

  static const List<Set<String>> _pretestHeaderAliases = [
    {'no', 'nomor'},
    {'pertanyaan', 'soal', 'pertanyaansoal'},
    {'opsia', 'pilihana'},
    {'opsib', 'pilihanb'},
    {'opsic', 'pilihanc'},
    {'opsid', 'pilihand'},
    {'kunci', 'kuncijawaban', 'kunciabcd', 'jawabanbenar'},
  ];

  static const Set<String> _posttestQuestionHeaderAliases = {
    'pertanyaan',
    'pertanyaanesai',
    'pertanyaanessay',
    'soal',
    'soalesai',
    'soalessay',
  };

  static const Set<String> _legacyPosttestWeightHeaderAliases = {
    'bobot',
    'bobotnilai',
  };

  static Future<List<int>> readSelectedFile(PlatformFile file) async {
    if (file.bytes != null) return file.bytes!;
    if (kIsWeb) {
      throw const ExcelQuestionImportException(
        'Data file tidak terbaca. Silakan pilih ulang file Excel.',
      );
    }
    final path = file.path;
    if (path == null || path.isEmpty) {
      throw const ExcelQuestionImportException(
        'Lokasi file tidak tersedia. Silakan pilih ulang file Excel.',
      );
    }
    return File(path).readAsBytes();
  }

  static List<ImportedExcelQuestion> parsePretest(List<int> bytes) {
    return _parsePretestRows(_readFirstWorksheet(bytes));
  }

  static List<ImportedExcelQuestion> parsePretestRows(
    List<List<dynamic>> sourceRows,
  ) {
    final rows = [
      for (var index = 0; index < sourceRows.length; index++)
        _ExcelWorksheetRow(
          index + 1,
          sourceRows[index].map(_dynamicCellToString).toList(),
        ),
    ];
    return _parsePretestRows(rows);
  }

  static List<ImportedExcelQuestion> _parsePretestRows(
    List<_ExcelWorksheetRow> rows,
  ) {
    final headerIndex = _headerRowIndex(rows);
    final header = rows[headerIndex];
    if (header.cells.length != _pretestHeaderAliases.length ||
        !_pretestHeaderAliases.asMap().entries.every(
              (entry) => entry.value.contains(_normalizeHeader(
                _cellAt(header.cells, entry.key),
              )),
            )) {
      throw const ExcelQuestionImportException(
        'Header Pretest tidak sesuai. Urutan kolom yang diperlukan: No, '
        'Pertanyaan, Opsi A, Opsi B, Opsi C, Opsi D, Kunci Jawaban.',
      );
    }

    final questions = <ImportedExcelQuestion>[];
    final seenQuestions = <String, int>{};
    for (final row in rows.skip(headerIndex + 1)) {
      if (_isEmptyRow(row.cells)) continue;
      if (row.cells.length != _pretestHeaderAliases.length) {
        throw ExcelQuestionImportException(
          'Jumlah kolom pada baris ${row.rowNumber} tidak sesuai dengan '
          'format Pretest (harus 7 kolom).',
        );
      }
      _validateQuestionNumber(row, 'Pretest');
      final question = _requiredCell(row, 1, 'Pertanyaan');
      final options = List<String>.generate(
        4,
        (index) => _requiredCell(
          row,
          index + 2,
          'Opsi ${String.fromCharCode(65 + index)}',
        ),
      );
      final answer = _requiredCell(row, 6, 'Kunci Jawaban').toUpperCase();
      const answerIndices = {
        'A': 0,
        'B': 1,
        'C': 2,
        'D': 3,
        '0': 0,
        '1': 1,
        '2': 2,
        '3': 3,
      };
      final answerIndex = answerIndices[answer];
      if (answerIndex == null) {
        throw ExcelQuestionImportException(
          'Kunci jawaban pada baris ${row.rowNumber} harus A, B, C, D, '
          'atau indeks 0–3.',
        );
      }
      _validateUniqueQuestion(question, row, seenQuestions);
      _ensureQuestionLimit(questions.length + 1, row.rowNumber);
      questions.add(
        ImportedExcelQuestion(
          rowNumber: row.rowNumber,
          question: question,
          fields: {
            'pertanyaan': question,
            'opsi': options,
            'jawaban_benar': answerIndex,
            'jenis_soal': 'pretest',
          },
        ),
      );
    }
    _ensureQuestionsExist(questions, 'Pretest');
    return questions;
  }

  static List<ImportedExcelQuestion> parsePosttest(List<int> bytes) {
    final rows = _readFirstWorksheet(bytes);
    final headerIndex = _headerRowIndex(rows);
    final header = rows[headerIndex];
    final headerHasLegacyWeight = header.cells.length == 3 &&
        _legacyPosttestWeightHeaderAliases
            .contains(_normalizeHeader(_cellAt(header.cells, 2)));
    final hasValidHeader =
        {'no', 'nomor'}.contains(_normalizeHeader(_cellAt(header.cells, 0))) &&
            _posttestQuestionHeaderAliases
                .contains(_normalizeHeader(_cellAt(header.cells, 1))) &&
            (header.cells.length == 2 || headerHasLegacyWeight);
    if (!hasValidHeader) {
      throw const ExcelQuestionImportException(
        'Header Posttest tidak sesuai. Format terbaru menggunakan kolom: '
        'No, Pertanyaan Esai.',
      );
    }

    final questions = <ImportedExcelQuestion>[];
    final seenQuestions = <String, int>{};
    for (final row in rows.skip(headerIndex + 1)) {
      if (_isEmptyRow(row.cells)) continue;
      if (row.cells.length < 2 ||
          row.cells.length > (headerHasLegacyWeight ? 3 : 2)) {
        throw ExcelQuestionImportException(
          'Jumlah kolom pada baris ${row.rowNumber} tidak sesuai dengan '
          'format Posttest (No, Pertanyaan Esai).',
        );
      }

      _validateQuestionNumber(row, 'Posttest');
      final question = _requiredCell(row, 1, 'Pertanyaan Esai');

      _validateUniqueQuestion(question, row, seenQuestions);
      _ensureQuestionLimit(questions.length + 1, row.rowNumber);
      questions.add(
        ImportedExcelQuestion(
          rowNumber: row.rowNumber,
          question: question,
          fields: {
            'pertanyaan': question,
            'tipe': 'essay',
          },
        ),
      );
    }
    _ensureQuestionsExist(questions, 'Posttest');
    return questions;
  }

  static Future<int> importWorkbook({
    required FirebaseFirestore firestore,
    required List<int> bytes,
    required bool isPosttest,
  }) async {
    final questions = isPosttest ? parsePosttest(bytes) : parsePretest(bytes);
    final packageId =
        isPosttest ? 'paket_utama_posttest' : 'paket_utama_pretest';
    return saveQuestions(
      firestore: firestore,
      packageId: packageId,
      questions: questions,
    );
  }

  static Future<int> saveQuestions({
    required FirebaseFirestore firestore,
    required String packageId,
    required List<ImportedExcelQuestion> questions,
  }) async {
    if (questions.isEmpty) {
      throw const ExcelQuestionImportException(
        'Tidak ada soal valid untuk diimpor.',
      );
    }
    if (questions.length > maximumQuestions) {
      throw const ExcelQuestionImportException(
        'Satu file hanya dapat memuat maksimal 500 soal agar seluruh '
        'penyimpanan dapat dilakukan sekaligus.',
      );
    }

    final collection = firestore
        .collection('bank_soal')
        .doc(packageId)
        .collection('daftar_soal');
    final existingSnapshot = await collection.get();
    final existingQuestions = existingSnapshot.docs
        .map((document) => document.data()['pertanyaan']?.toString())
        .whereType<String>()
        .map(_normalizeQuestion)
        .toSet();

    for (final question in questions) {
      if (!existingQuestions.add(question.normalizedQuestion)) {
        throw ExcelQuestionImportException(
          'Soal pada baris ${question.rowNumber} sudah ada di Bank Soal. '
          'Tidak ada soal dari file ini yang disimpan.',
        );
      }
    }

    final references = questions
        .map(
          (question) => collection.doc(
            'import_${sha256.convert(utf8.encode(question.normalizedQuestion))}',
          ),
        )
        .toList();

    await firestore.runTransaction((transaction) async {
      final existingDocuments = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final reference in references) {
        existingDocuments.add(await transaction.get(reference));
      }
      final duplicateIndex =
          existingDocuments.indexWhere((document) => document.exists);
      if (duplicateIndex >= 0) {
        throw ExcelQuestionImportException(
          'Soal pada baris ${questions[duplicateIndex].rowNumber} sudah '
          'pernah diimpor. Tidak ada soal dari file ini yang disimpan.',
        );
      }

      for (var index = 0; index < questions.length; index++) {
        transaction.set(references[index], {
          ...questions[index].fields,
          'created_at': FieldValue.serverTimestamp(),
        });
      }
    });

    return questions.length;
  }

  static Future<bool> downloadTemplate({required bool isPosttest}) async {
    final fileName = isPosttest
        ? 'Template_Posttest_CORAZON.xlsx'
        : 'Template_Pretest_CORAZON.xlsx';
    final data = await rootBundle.load('assets/templates/$fileName');
    final bytes =
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final savedPath = await FilePicker.saveFile(
      dialogTitle: 'Simpan template Excel CORAZON',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      bytes: bytes,
    );
    return savedPath != null;
  }

  static String messageForError(Object error) {
    if (error is ExcelQuestionImportException) return error.message;
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' =>
          'Penyimpanan soal ditolak. Periksa izin akses.',
        'unavailable' ||
        'deadline-exceeded' =>
          'Koneksi bermasalah. Periksa internet lalu coba lagi.',
        _ => 'Soal belum dapat disimpan. Coba lagi.',
      };
    }
    return 'Gagal memproses file Excel. Pastikan file .xlsx valid dan '
        'coba lagi.';
  }

  static List<_ExcelWorksheetRow> _readFirstWorksheet(List<int> bytes) {
    if (bytes.isEmpty) {
      throw const ExcelQuestionImportException(
        'File Excel kosong. Pilih file .xlsx yang berisi worksheet.',
      );
    }

    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      _readXmlPart(archive, '[Content_Types].xml');
      final workbook = _readXmlPart(archive, 'xl/workbook.xml');
      final relationships = _readXmlPart(archive, 'xl/_rels/workbook.xml.rels');
      final sheetElements =
          workbook.findAllElements('sheet', namespace: '*').toList();
      if (sheetElements.isEmpty) {
        throw const ExcelQuestionImportException(
          'Workbook tidak memiliki worksheet.',
        );
      }

      final relationshipId = sheetElements.first.getAttribute(
        'id',
        namespace: _officeRelationshipNamespace,
      );
      if (relationshipId == null) {
        throw const ExcelQuestionImportException(
          'Worksheet pertama pada file Excel tidak memiliki relasi yang valid.',
        );
      }

      String? worksheetTarget;
      String? sharedStringsTarget;
      for (final relationship in relationships.findAllElements(
        'Relationship',
        namespace: '*',
      )) {
        final type = relationship.getAttribute('Type') ?? '';
        final target = relationship.getAttribute('Target');
        if (target == null) continue;
        if (relationship.getAttribute('Id') == relationshipId &&
            type.endsWith('/worksheet')) {
          worksheetTarget = target;
        }
        if (type.endsWith('/sharedStrings')) {
          sharedStringsTarget = target;
        }
      }
      if (worksheetTarget == null) {
        throw const ExcelQuestionImportException(
          'Worksheet pertama tidak dapat ditemukan di dalam file Excel.',
        );
      }

      final worksheetPath = _resolveWorkbookTarget(worksheetTarget);
      final worksheet = _readXmlPart(archive, worksheetPath);
      final sharedStrings = _readSharedStrings(archive, sharedStringsTarget);
      final sheetDataElements =
          worksheet.findAllElements('sheetData', namespace: '*');
      if (sheetDataElements.isEmpty) {
        throw const ExcelQuestionImportException(
          'Worksheet pertama tidak berisi baris data.',
        );
      }

      final rows = <_ExcelWorksheetRow>[];
      for (final rowElement
          in sheetDataElements.first.findElements('row', namespace: '*')) {
        final rowNumber =
            int.tryParse(rowElement.getAttribute('r') ?? '') ?? rows.length + 1;
        final cellValues = <String?>[];
        var nextColumn = 0;
        for (final cell in rowElement.findElements('c', namespace: '*')) {
          final reference = cell.getAttribute('r');
          final column = reference == null
              ? nextColumn
              : _columnIndex(reference, rowNumber);
          if (column < 0 || column >= 256) {
            throw ExcelQuestionImportException(
              'Worksheet memiliki kolom yang tidak didukung pada baris '
              '$rowNumber.',
            );
          }
          while (cellValues.length <= column) {
            cellValues.add(null);
          }
          cellValues[column] = _readCellValue(cell, sharedStrings, rowNumber);
          nextColumn = column + 1;
        }
        while (cellValues.isNotEmpty &&
            (cellValues.last?.trim().isEmpty ?? true)) {
          cellValues.removeLast();
        }
        rows.add(_ExcelWorksheetRow(rowNumber, cellValues));
      }
      return rows;
    } on ExcelQuestionImportException {
      rethrow;
    } catch (_) {
      throw const ExcelQuestionImportException(
        'File bukan .xlsx yang valid atau strukturnya rusak. Simpan ulang '
        'sebagai .xlsx dari Microsoft Excel, Google Sheets, atau OpenPyXL.',
      );
    }
  }

  static XmlDocument _readXmlPart(Archive archive, String path) {
    final file = archive.findFile(path);
    if (file == null) {
      throw ExcelQuestionImportException(
        'Bagian "$path" tidak ditemukan. Pastikan file memiliki format '
        'Office Open XML (.xlsx).',
      );
    }
    try {
      return XmlDocument.parse(utf8.decode(file.content as List<int>));
    } catch (_) {
      throw ExcelQuestionImportException(
        'Bagian "$path" pada file Excel tidak dapat dibaca.',
      );
    }
  }

  static List<String> _readSharedStrings(
    Archive archive,
    String? target,
  ) {
    final path = target == null
        ? (archive.findFile('xl/sharedStrings.xml') == null
            ? null
            : 'xl/sharedStrings.xml')
        : _resolveWorkbookTarget(target);
    if (path == null) return const [];

    final document = _readXmlPart(archive, path);
    return document
        .findAllElements('si', namespace: '*')
        .map(_richText)
        .toList();
  }

  static String _richText(XmlElement element) {
    final parts = <String>[];
    for (final child in element.children.whereType<XmlElement>()) {
      if (child.name.local == 't') {
        parts.add(child.innerText);
      } else if (child.name.local == 'r') {
        parts.addAll(
          child
              .findAllElements('t', namespace: '*')
              .map((textElement) => textElement.innerText),
        );
      }
    }
    return parts.join();
  }

  static String? _readCellValue(
    XmlElement cell,
    List<String> sharedStrings,
    int rowNumber,
  ) {
    final type = cell.getAttribute('t');
    if (type == 'inlineStr') {
      final inlineStrings = cell.findElements('is', namespace: '*');
      return inlineStrings.isEmpty ? '' : _richText(inlineStrings.first);
    }

    final valueElements = cell.findElements('v', namespace: '*');
    if (valueElements.isEmpty) return null;
    final value = valueElements.first.innerText;

    if (type == 's') {
      final index = int.tryParse(value);
      if (index == null || index < 0 || index >= sharedStrings.length) {
        throw ExcelQuestionImportException(
          'Indeks teks bersama pada baris $rowNumber tidak valid.',
        );
      }
      return sharedStrings[index];
    }
    if (type == 'e') {
      throw ExcelQuestionImportException(
        'Worksheet berisi nilai error pada baris $rowNumber.',
      );
    }
    if (type == 'b') return value == '1' ? 'TRUE' : 'FALSE';
    return value;
  }

  static int _columnIndex(String reference, int rowNumber) {
    final match = RegExp(r'^([A-Za-z]+)').firstMatch(reference);
    if (match == null) {
      throw ExcelQuestionImportException(
        'Referensi sel pada baris $rowNumber tidak valid.',
      );
    }
    var column = 0;
    for (final codeUnit in match.group(1)!.toUpperCase().codeUnits) {
      column = column * 26 + codeUnit - 64;
    }
    return column - 1;
  }

  static String _resolveWorkbookTarget(String target) {
    final normalizedTarget = target.replaceAll('\\', '/');
    final rootedTarget = normalizedTarget.startsWith('/')
        ? normalizedTarget.substring(1)
        : normalizedTarget.startsWith('xl/')
            ? normalizedTarget
            : 'xl/$normalizedTarget';
    final segments = <String>[];
    for (final segment in rootedTarget.split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        if (segments.isNotEmpty) segments.removeLast();
      } else {
        segments.add(segment);
      }
    }
    return segments.join('/');
  }

  static int _headerRowIndex(List<_ExcelWorksheetRow> rows) {
    final index = rows.indexWhere((row) => !_isEmptyRow(row.cells));
    if (index < 0) {
      throw const ExcelQuestionImportException(
        'Worksheet tidak memiliki header atau data soal.',
      );
    }
    return index;
  }

  static void _validateQuestionNumber(_ExcelWorksheetRow row, String type) {
    final value = num.tryParse(_cellAt(row.cells, 0));
    if (value == null || !value.isFinite || value <= 0 || value % 1 != 0) {
      throw ExcelQuestionImportException(
        'Nomor soal pada baris ${row.rowNumber} harus berupa bilangan '
        'bulat positif ($type).',
      );
    }
  }

  static String _requiredCell(
    _ExcelWorksheetRow row,
    int index,
    String label,
  ) {
    final value = _cellAt(row.cells, index).trim();
    if (value.isEmpty) {
      throw ExcelQuestionImportException(
        '$label wajib diisi pada baris ${row.rowNumber}.',
      );
    }
    return value;
  }

  static void _validateUniqueQuestion(
    String question,
    _ExcelWorksheetRow row,
    Map<String, int> seenQuestions,
  ) {
    final normalized = _normalizeQuestion(question);
    final previousRow = seenQuestions[normalized];
    if (previousRow != null) {
      throw ExcelQuestionImportException(
        'Pertanyaan pada baris ${row.rowNumber} duplikat dengan baris '
        '$previousRow. Tidak ada soal yang disimpan.',
      );
    }
    seenQuestions[normalized] = row.rowNumber;
  }

  static void _ensureQuestionLimit(int count, int rowNumber) {
    if (count > maximumQuestions) {
      throw ExcelQuestionImportException(
        'File melebihi batas 500 soal. Baris $rowNumber tidak diproses; '
        'tidak ada soal dari file ini yang disimpan.',
      );
    }
  }

  static void _ensureQuestionsExist(
    List<ImportedExcelQuestion> questions,
    String type,
  ) {
    if (questions.isEmpty) {
      throw ExcelQuestionImportException(
        'Tidak ada soal $type yang valid di worksheet.',
      );
    }
  }

  static bool _isEmptyRow(List<String?> cells) =>
      cells.every((cell) => cell?.trim().isEmpty ?? true);

  static String _cellAt(List<String?> cells, int index) =>
      index < cells.length ? cells[index]?.trim() ?? '' : '';

  static String _normalizeHeader(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _normalizeQuestion(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String? _dynamicCellToString(dynamic value) => value?.toString();
}

class _ExcelWorksheetRow {
  const _ExcelWorksheetRow(this.rowNumber, this.cells);

  final int rowNumber;
  final List<String?> cells;
}

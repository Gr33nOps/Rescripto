import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rescripto/models/ai_model.dart';
import 'package:rescripto/services/local_llm_service.dart';
import 'package:rescripto/services/model_manager.dart';

/// Serves [bytes] and answers a range past the end with 416, like Hugging Face.
class _RangeAdapter implements HttpClientAdapter {
  _RangeAdapter(this.bytes);

  final Uint8List bytes;
  final List<String?> ranges = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final range = options.headers['Range'] as String?;
    ranges.add(range);
    if (range == null) return ResponseBody.fromBytes(bytes, 200);
    final start = int.parse(RegExp(r'\d+').firstMatch(range)!.group(0)!);
    if (start >= bytes.length) return ResponseBody.fromBytes(const [], 416);
    return ResponseBody.fromBytes(bytes.sublist(start), 206);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final bytes = Uint8List.fromList([
    0x47, 0x47, 0x55, 0x46, //
    ...List.generate(1000, (i) => i % 251),
  ]);
  final model = AiModel(
    id: 'test',
    name: 'Test',
    family: ModelFamily.gemma,
    parameters: '1B',
    quant: 'Q4',
    fileName: 'test.gguf',
    downloadUrl: 'https://example.test/test.gguf',
    sizeMb: 1,
    sizeBytes: bytes.length,
    sha256: sha256.convert(bytes).toString(),
    contextSize: 4096,
    isDefault: false,
  );

  late Directory tempDir;
  late _RangeAdapter adapter;
  late ModelManager manager;
  late File part;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('rescripto_models');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => tempDir.path);
    adapter = _RangeAdapter(bytes);
    manager = ModelManager(dio: Dio()..httpClientAdapter = adapter);
    part = File('${await LocalLlmService.filePathFor(model)}.part');
  });

  tearDown(() {
    manager.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    tempDir.deleteSync(recursive: true);
  });

  test('finishes a complete download that was never verified', () async {
    part.writeAsBytesSync(bytes);

    await manager.download(model);

    expect(manager.progressFor(model.id)?.status, DownloadStatus.completed);
    expect(await manager.isInstalled(model), isTrue);
    expect(adapter.ranges, isEmpty);
  });

  test('a corrupt complete download is removed so a retry succeeds', () async {
    part.writeAsBytesSync(Uint8List(bytes.length));

    await manager.download(model);
    expect(manager.progressFor(model.id)?.status, DownloadStatus.failed);
    expect(part.existsSync(), isFalse);

    await manager.download(model);
    expect(await manager.isInstalled(model), isTrue);
  });

  test('resumes a partial download from where it stopped', () async {
    part.writeAsBytesSync(bytes.sublist(0, 400));

    await manager.download(model);

    expect(adapter.ranges, ['bytes=400-']);
    expect(await manager.isInstalled(model), isTrue);
  });
}

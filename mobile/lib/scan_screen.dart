import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'device_form.dart';
import 'ecowatt_ui.dart';
import 'image_ocr.dart';

Set<String> wattCandidates(String text) {
  final pattern = RegExp(
    r'(?<![\d.,\p{L}])([0-9]+(?:[.,][0-9]+)?)\s*(kw|w)(?![\p{L}\d])',
    caseSensitive: false,
    unicode: true,
  );
  final values = <String>{};
  for (final match in pattern.allMatches(text)) {
    final raw = match[1]!;
    final multiplier = match[2]!.toLowerCase() == 'kw' ? 1000 : 1;
    if (multiplier == 1 && RegExp(r'[,.]\d{3}$').hasMatch(raw)) continue;
    final watts = double.parse(raw.replaceAll(',', '.')) * multiplier;
    if (watts >= .01 && watts <= 100000) values.add(watts.toStringAsFixed(2));
  }
  return values;
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.onConfirm, this.api});

  final Future<bool> Function(String?, String?) onConfirm;
  final Api? api;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final picker = ImagePicker();
  XFile? image;
  String? extracted;
  String? selected;
  String? error;
  String? suggestedCategory;
  num? score;
  bool photoMode = false;
  bool analyzed = false;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    recover();
  }

  Future<void> recover() async {
    try {
      final result = await picker.retrieveLostData();
      if (!mounted) return;
      if (result.files?.isNotEmpty == true) {
        await recognize(result.files!.first);
      }
      if (result.exception != null && mounted) {
        setState(() => error = 'Không khôi phục được ảnh.');
      }
    } catch (_) {
      // The picker can still be opened explicitly if there is no recoverable result.
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose(ImageSource source) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await picker.pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 2400,
      );
      if (file != null && mounted) await recognize(file);
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = photoMode
              ? errorMessage(failure)
              : 'Không đọc được ảnh. Hãy kiểm tra quyền và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> recognize(XFile file) async {
    setState(() {
      image = file;
      extracted = null;
      selected = null;
      suggestedCategory = null;
      score = null;
      analyzed = false;
    });
    if (photoMode) {
      if (await file.length() > 5 * 1024 * 1024) {
        if (mounted) {
          setState(() => error = 'Ảnh vượt quá 5 MB. Hãy chọn ảnh nhỏ hơn.');
        }
        return;
      }
      final result = await widget.api!.recognizeAppliance(
        await file.readAsBytes(),
      );
      if (mounted) {
        setState(() {
          suggestedCategory = result['category'] as String?;
          score = result['score'] as num?;
          analyzed = true;
        });
      }
      return;
    }
    final text = await readImageText(file.path);
    if (!mounted) return;
    final candidates = wattCandidates(text);
    setState(() {
      extracted = text;
      selected = candidates.length == 1 ? candidates.single : null;
    });
    final api = widget.api;
    if (api != null && text.trim().isNotEmpty) {
      try {
        final result =
            await api.request(
                  'ai/suggest-appliance-from-label',
                  method: 'POST',
                  data: {'text': text},
                )
                as Map;
        if (mounted) {
          setState(() => suggestedCategory = result['category'] as String?);
        }
      } on Exception {
        // OCR values stay usable when the optional label suggestion fails.
      }
    }
  }

  Future<void> confirm({bool manual = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final saved = await widget.onConfirm(
        manual ? null : selected,
        suggestedCategory,
      );
      if (saved && mounted) setMode(photoMode);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void setMode(bool photo) => setState(() {
    photoMode = photo;
    image = null;
    selected = null;
    extracted = null;
    suggestedCategory = null;
    score = null;
    analyzed = false;
    error = null;
  });

  @override
  Widget build(BuildContext context) {
    final candidates = wattCandidates(extracted ?? '');
    final suggestion = deviceTypes[suggestedCategory]?.$1;
    final watts = selected?.replaceAll('.', ',');
    final needsChoice = candidates.isNotEmpty && watts == null;
    final action = switch ((watts, needsChoice, suggestion)) {
      (final value?, _, _) => 'Dùng $value W',
      (_, true, _) => 'Chọn công suất để tiếp tục',
      (_, _, String()) => 'Dùng danh mục gợi ý',
      _ => 'Nhập công suất thủ công',
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: [
        Material(
          color: const Color(0xFF17362B),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: EcoBadge(
                    photoMode
                        ? 'Chụp riêng một thiết bị'
                        : 'Đưa nhãn công suất vào khung ảnh',
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 148,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (image != null)
                        Image.file(
                          File(image!.path),
                          fit: BoxFit.contain,
                          errorBuilder: (_, error, stack) => const Center(
                            child: Text(
                              'Không xem được ảnh',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        )
                      else
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.document_scanner_outlined,
                                color: Color(0xFFB9EBD4),
                                size: 40,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                photoMode
                                    ? 'Khung xem ảnh thiết bị'
                                    : 'Khung xem ảnh nhãn',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFFCDEADD),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const IgnorePointer(
                        child: CustomPaint(painter: _ScanCorners()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 9),
                Center(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      if (widget.api == null)
                        const EcoBadge('Đọc nhãn OCR')
                      else ...[
                        ChoiceChip(
                          label: const Text('Đọc nhãn OCR'),
                          selected: !photoMode,
                          onSelected: busy
                              ? null
                              : (selected) {
                                  if (selected) setMode(false);
                                },
                        ),
                        ChoiceChip(
                          label: const Text('Nhận diện ảnh'),
                          selected: photoMode,
                          onSelected: busy
                              ? null
                              : (selected) {
                                  if (selected) setMode(true);
                                },
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Flexible(
                      child: TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => choose(ImageSource.gallery),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 17,
                        ),
                        label: const Text(
                          'Thư viện',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: photoMode ? 'Chụp thiết bị' : 'Chụp nhãn',
                      onPressed: busy ? null : () => choose(ImageSource.camera),
                      style: IconButton.styleFrom(
                        backgroundColor: ecoGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                        side: const BorderSide(
                          color: Color(0xFFD4F6E6),
                          width: 2,
                        ),
                      ),
                      icon: const Icon(Icons.document_scanner_outlined),
                    ),
                    Flexible(
                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () => choose(ImageSource.camera),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        child: Text(
                          photoMode ? 'Chụp thiết bị' : 'Chụp nhãn',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        EcoPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 29,
                  height: 3,
                  decoration: BoxDecoration(
                    color: ecoLine,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    photoMode
                        ? 'Kết quả nhận diện ảnh'
                        : 'Kết quả đọc nhãn OCR',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: ecoInk,
                    ),
                  ),
                  if (candidates.isNotEmpty || suggestion != null)
                    const EcoBadge(
                      'Cần xác nhận',
                      tint: Color(0xFFF9EDDB),
                      foreground: Color(0xFF80540E),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                photoMode
                    ? analyzed && suggestion == null
                          ? 'Chưa nhận diện đủ chắc chắn. Bạn có thể chọn danh mục thủ công.'
                          : 'Ảnh được gửi đến backend EcoWatt để gợi ý loại thiết bị.'
                    : extracted == null
                    ? 'Chụp hoặc chọn ảnh nhãn để đọc công suất.'
                    : candidates.isEmpty
                    ? 'Chưa tìm thấy giá trị W hoặc kW phù hợp. Bạn có thể nhập tay.'
                    : candidates.length == 1
                    ? 'Kiểm tra công suất đọc được rồi bấm Dùng để điền vào form thiết bị.'
                    : 'Nhãn có nhiều mức công suất. Chọn đúng giá trị trước khi tiếp tục.',
                style: const TextStyle(fontSize: 12, color: ecoMuted),
              ),
              if (suggestion != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Gợi ý: $suggestion${score == null ? ' từ chữ trên nhãn' : ' · Điểm mô hình ${(score! * 100).round()}%'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: ecoGreen,
                  ),
                ),
              ],
              if (candidates.isNotEmpty) ...[
                const SizedBox(height: 10),
                const EcoSectionLabel('CÔNG SUẤT ĐỊNH MỨC'),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final candidate in candidates)
                      ChoiceChip(
                        label: Text('${candidate.replaceAll('.', ',')} W'),
                        selected: selected == candidate,
                        onSelected: busy
                            ? null
                            : (value) {
                                if (value) setState(() => selected = candidate);
                              },
                      ),
                  ],
                ),
              ],
              if (extracted?.isNotEmpty == true)
                ExpansionTile(
                  title: const Text('Văn bản đã đọc'),
                  children: [SelectableText(extracted!)],
                ),
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ecoMint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: ecoGreen, size: 16),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Kiểm tra kết quả trước khi lưu. Bạn có thể sửa danh mục, công suất và thông tin thiết bị ở bước sau.',
                          style: TextStyle(color: ecoMuted, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  if (image != null)
                    OutlinedButton(
                      onPressed: busy ? null : () => choose(ImageSource.camera),
                      child: const Text('Quét lại'),
                    ),
                  if (candidates.isNotEmpty)
                    TextButton(
                      onPressed: busy ? null : () => confirm(manual: true),
                      child: const Text('Nhập tay'),
                    ),
                  FilledButton.icon(
                    onPressed: busy || needsChoice ? null : confirm,
                    icon: Icon(
                      selected == null ? Icons.edit_outlined : Icons.check,
                      size: 18,
                    ),
                    label: Text(action),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScanCorners extends CustomPainter {
  const _ScanCorners();

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * .72,
      height: size.height - 16,
    );
    final outline = Paint()
      ..color = const Color(0xFF7FDBAE)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final (corner, x, y) in [
      (box.topLeft, 1, 1),
      (box.topRight, -1, 1),
      (box.bottomLeft, 1, -1),
      (box.bottomRight, -1, -1),
    ]) {
      final path = Path()
        ..moveTo(corner.dx, corner.dy + 13 * y)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx + 13 * x, corner.dy);
      canvas.drawPath(path, outline);
    }
  }

  @override
  bool shouldRepaint(covariant _ScanCorners oldDelegate) => false;
}

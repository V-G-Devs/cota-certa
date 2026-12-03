import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'conversor_imagem_base.dart';

export 'conversor_imagem_base.dart';

/// Usa o decodificador do próprio navegador (o Safari abre HEIC; o Chrome não) e um canvas para
/// reduzir e reencodar em JPEG 0,9. Tudo na aba, sem enviar nada antes.
class ConversorImagemNavegador implements ConversorImagem {
  const ConversorImagemNavegador();

  @override
  Future<Uint8List?> paraJpeg(Uint8List bytes, {required int maxPixels}) async {
    final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS));
    try {
      final img = web.HTMLImageElement()..src = url;
      try {
        await img.decode().toDart;
      } on Object {
        return null;
      }
      final w = img.naturalWidth, h = img.naturalHeight;
      if (w == 0 || h == 0) return null;
      final escala = math.min(1.0, math.sqrt(maxPixels / (w * h)));
      final lw = math.max(1, (w * escala).floor()),
          lh = math.max(1, (h * escala).floor());
      final canvas = web.HTMLCanvasElement()
        ..width = lw
        ..height = lh;
      (canvas.getContext('2d')! as web.CanvasRenderingContext2D).drawImage(
        img,
        0,
        0,
        lw.toDouble(),
        lh.toDouble(),
      );
      final pronto = Completer<web.Blob?>();
      canvas.toBlob(
        ((web.Blob? b) => pronto.complete(b)).toJS,
        'image/jpeg',
        0.9.toJS,
      );
      final blob = await pronto.future;
      if (blob == null) return null;
      final buffer = await blob.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } finally {
      web.URL.revokeObjectURL(url);
    }
  }
}

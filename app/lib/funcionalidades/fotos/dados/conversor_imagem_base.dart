import 'dart:typed_data';

/// Decodifica a imagem no navegador e reencoda em JPEG com no máximo [maxPixels] pixels.
/// Devolve null quando o navegador não abre o formato (ex.: HEIC no Chrome).
abstract class ConversorImagem {
  Future<Uint8List?> paraJpeg(Uint8List bytes, {required int maxPixels});
}

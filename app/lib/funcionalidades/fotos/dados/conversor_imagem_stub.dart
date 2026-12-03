import 'dart:typed_data';

import 'conversor_imagem_base.dart';

export 'conversor_imagem_base.dart';

/// Fora do navegador não há decodificador: nada é convertido.
class ConversorImagemNavegador implements ConversorImagem {
  const ConversorImagemNavegador();

  @override
  Future<Uint8List?> paraJpeg(
    Uint8List bytes, {
    required int maxPixels,
  }) async => null;
}

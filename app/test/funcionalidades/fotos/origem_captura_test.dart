import 'dart:convert';
import 'dart:typed_data';

import 'package:cota_certa/funcionalidades/fotos/dados/origem_captura.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('origemCaptura identifica camera recente, galeria ou null', () {
    final abertoEm = DateTime.utc(2026, 12, 31, 21, 0, 0);

    expect(
      origemCaptura(
        viaCamera: true,
        abertoEm: abertoEm,
        ultimaModificacao: DateTime.utc(2026, 12, 31, 21, 0, 3),
      ),
      'camera',
    );
    expect(
      origemCaptura(
        viaCamera: true,
        abertoEm: abertoEm,
        ultimaModificacao: DateTime.utc(2026, 12, 31, 20, 10, 0),
      ),
      isNull,
    );
    expect(
      origemCaptura(
        viaCamera: true,
        abertoEm: abertoEm,
        ultimaModificacao: null,
      ),
      isNull,
    );
    expect(
      origemCaptura(
        viaCamera: false,
        abertoEm: abertoEm,
        ultimaModificacao: DateTime.utc(2026, 12, 31, 20, 10, 0),
      ),
      'galeria',
    );
  });

  test('sha256Hex calcula hash padrao para abc', () {
    final bytes = Uint8List.fromList(utf8.encode('abc'));
    expect(
      sha256Hex(bytes),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });
}

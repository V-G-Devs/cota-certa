import 'dart:convert';
import 'dart:typed_data';

import 'package:cota_certa/funcionalidades/fotos/dados/preparo_foto.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';

/// JPEG mínimo só com o cabeçalho (APP0 + SOF), como o apoio dos testes da Edge.
Uint8List jpeg(int largura, int altura, {int sof = 0xc0}) =>
    Uint8List.fromList([
      0xff, 0xd8, //
      0xff,
      0xe0,
      0x00,
      0x10,
      0x4a,
      0x46,
      0x49,
      0x46,
      0x00,
      0x01,
      0x01,
      0x00,
      0x00,
      0x01,
      0x00,
      0x01,
      0x00,
      0x00,
      0xff,
      sof,
      0x00,
      0x11,
      0x08,
      altura >> 8,
      altura & 255,
      largura >> 8,
      largura & 255,
      0x03,
      0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
      0xff, 0xd9,
    ]);

Uint8List png(int largura, int altura) {
  final b = Uint8List(33);
  b.setAll(0, [
    0x89,
    0x50,
    0x4e,
    0x47,
    0x0d,
    0x0a,
    0x1a,
    0x0a,
    0,
    0,
    0,
    13,
    0x49,
    0x48,
    0x44,
    0x52,
  ]);
  ByteData.sublistView(b)
    ..setUint32(16, largura)
    ..setUint32(20, altura);
  return b;
}

/// Início de um arquivo HEIF/HEIC (caixa ftyp), como o iPhone grava por padrão.
Uint8List heic([String marca = 'heic']) => Uint8List.fromList([
  0,
  0,
  0,
  0x18,
  ...ascii.encode('ftyp'),
  ...ascii.encode(marca),
  0,
  0,
  0,
  0,
  ...ascii.encode('mif1'),
]);

class _ConversorFalso implements ConversorImagem {
  _ConversorFalso(this.resposta);

  final Uint8List? resposta;
  final List<int> maxPixelsPedidos = [];

  @override
  Future<Uint8List?> paraJpeg(Uint8List bytes, {required int maxPixels}) async {
    maxPixelsPedidos.add(maxPixels);
    return resposta;
  }
}

void main() {
  test('formato pelos bytes, nunca pelo nome ou pelo mime do seletor', () {
    expect(formatoPelosBytes(jpeg(10, 10)), FormatoImagem.jpeg);
    expect(formatoPelosBytes(png(10, 10)), FormatoImagem.png);
    expect(
      formatoPelosBytes(
        Uint8List.fromList([
          ...ascii.encode('RIFF'),
          0,
          0,
          0,
          0,
          ...ascii.encode('WEBP'),
        ]),
      ),
      FormatoImagem.webp,
    );
    expect(formatoPelosBytes(heic()), FormatoImagem.heic);
    expect(formatoPelosBytes(heic('heix')), FormatoImagem.heic);
    expect(formatoPelosBytes(heic('mif1')), FormatoImagem.heic);
    expect(
      formatoPelosBytes(Uint8List.fromList(ascii.encode('GIF89a..'))),
      FormatoImagem.desconhecido,
    );
  });

  test('dimensões pelo cabeçalho de JPEG e PNG', () {
    expect(dimensoesImagem(jpeg(4032, 3024, sof: 0xc2)), (4032, 3024));
    expect(dimensoesImagem(png(800, 600)), (800, 600));
    expect(dimensoesImagem(heic()), isNull);
  });

  test(
    'foto até 8 MP segue com os bytes originais e o mime pelos bytes',
    () async {
      final conversor = _ConversorFalso(null);
      final original = png(3264, 2448);
      final p = await prepararFoto(original, conversor);
      expect(p.bytes, same(original));
      expect(p.mime, 'image/png');
      expect(p.convertida, isFalse);
      expect(conversor.maxPixelsPedidos, isEmpty);
    },
  );

  test('foto de 12 MP é reduzida no navegador para até 8 MP em JPEG', () async {
    final reduzida = jpeg(3464, 2598);
    final conversor = _ConversorFalso(reduzida);
    final p = await prepararFoto(jpeg(4032, 3024), conversor);
    expect(p.bytes, same(reduzida));
    expect(p.mime, 'image/jpeg');
    expect(p.convertida, isTrue);
    expect(conversor.maxPixelsPedidos, [maxPixelsFoto]);
    expect(maxPixelsFoto, 8000000);
  });

  test('HEIC vira JPEG quando o navegador abre o formato', () async {
    final convertida = jpeg(4032 ~/ 2, 3024 ~/ 2);
    final p = await prepararFoto(heic(), _ConversorFalso(convertida));
    expect(p.bytes, same(convertida));
    expect(p.mime, 'image/jpeg');
    expect(p.convertida, isTrue);
  });

  test('HEIC que o navegador não abre: erro claro antes de enviar', () async {
    await expectLater(
      prepararFoto(heic(), _ConversorFalso(null)),
      throwsA(
        isA<ErroApp>()
            .having((e) => e.codigo, 'codigo', 'formato_heic')
            .having((e) => e.mensagem, 'mensagem', contains('Mais compatível')),
      ),
    );
  });

  test(
    'foto grande que o navegador não consegue reduzir: imagem_grande_demais',
    () async {
      await expectLater(
        prepararFoto(jpeg(8000, 6000), _ConversorFalso(null)),
        throwsA(
          isA<ErroApp>().having(
            (e) => e.codigo,
            'codigo',
            'imagem_grande_demais',
          ),
        ),
      );
    },
  );

  test(
    'formato desconhecido: formato_nao_suportado sem tentar converter',
    () async {
      final conversor = _ConversorFalso(jpeg(10, 10));
      await expectLater(
        prepararFoto(Uint8List.fromList(ascii.encode('GIF89a..')), conversor),
        throwsA(
          isA<ErroApp>().having(
            (e) => e.codigo,
            'codigo',
            'formato_nao_suportado',
          ),
        ),
      );
      expect(conversor.maxPixelsPedidos, isEmpty);
    },
  );
}

import 'dart:convert';
import 'dart:typed_data';

import '../../../nucleo/erros.dart';
import 'conversor_imagem.dart';

export 'conversor_imagem.dart';

/// Teto de pixels por foto, o mesmo da Edge `publicar_evidencia` (`MAX_PIXELS`): acima disso a
/// versão borrada não cabe na memória da Edge. O navegador reduz antes de enviar.
const maxPixelsFoto = 8000000;

enum FormatoImagem { jpeg, png, webp, heic, desconhecido }

const _marcasHeif = {
  'heic',
  'heix',
  'hevc',
  'hevx',
  'heim',
  'heis',
  'mif1',
  'msf1',
};

/// Formato pelos bytes iniciais (o mime do seletor e a extensão não são confiáveis).
FormatoImagem formatoPelosBytes(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) {
    return FormatoImagem.jpeg;
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4e &&
      b[3] == 0x47) {
    return FormatoImagem.png;
  }
  if (b.length >= 12 &&
      ascii.decode(b.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
      ascii.decode(b.sublist(8, 12), allowInvalid: true) == 'WEBP') {
    return FormatoImagem.webp;
  }
  if (b.length >= 12 &&
      ascii.decode(b.sublist(4, 8), allowInvalid: true) == 'ftyp' &&
      _marcasHeif.contains(
        ascii.decode(b.sublist(8, 12), allowInvalid: true),
      )) {
    return FormatoImagem.heic;
  }
  return FormatoImagem.desconhecido;
}

/// (largura, altura) pelo cabeçalho de JPEG ou PNG; null nos demais casos (o navegador decide).
(int, int)? dimensoesImagem(Uint8List b) {
  switch (formatoPelosBytes(b)) {
    case FormatoImagem.png:
      if (b.length < 24) return null;
      final d = ByteData.sublistView(b);
      return (d.getUint32(16), d.getUint32(20));
    case FormatoImagem.jpeg:
      var i = 2;
      while (i + 9 < b.length) {
        if (b[i] != 0xff) return null;
        final m = b[i + 1];
        if (m == 0xff) {
          i++;
          continue;
        }
        if (m >= 0xc0 && m <= 0xcf && m != 0xc4 && m != 0xc8 && m != 0xcc) {
          return ((b[i + 7] << 8) | b[i + 8], (b[i + 5] << 8) | b[i + 6]);
        }
        if (m == 0xd8 || (m >= 0xd0 && m <= 0xd7) || m == 0x01) {
          i += 2;
          continue;
        }
        i += 2 + ((b[i + 2] << 8) | b[i + 3]);
      }
      return null;
    case FormatoImagem.webp:
    case FormatoImagem.heic:
    case FormatoImagem.desconhecido:
      return null;
  }
}

class FotoPreparada {
  const FotoPreparada({
    required this.bytes,
    required this.mime,
    required this.convertida,
  });

  /// Bytes que vão para o servidor; o hash é calculado sobre eles.
  final Uint8List bytes;
  final String mime;

  /// true quando o navegador reencodou (HEIC ou acima de [maxPixelsFoto]).
  final bool convertida;
}

const mensagemHeic =
    'Esta foto está em HEIC, formato que este navegador não abre. No iPhone, escolha '
    'Ajustes > Câmera > Formatos > Mais compatível e tire a foto de novo, ou envie pelo Safari.';

/// Deixa a foto pronta para o envio antes de entrar na fila: mantém os bytes originais quando já
/// servem; converte HEIC e reduz fotos acima de [maxPixelsFoto] para JPEG no navegador; recusa o
/// resto com mensagem clara, em vez de deixar o servidor recusar depois do upload.
Future<FotoPreparada> prepararFoto(
  Uint8List bytes,
  ConversorImagem conversor,
) async {
  final formato = formatoPelosBytes(bytes);
  if (formato == FormatoImagem.desconhecido) {
    throw ErroApp(
      'formato_nao_suportado',
      mensagemDoCodigo('formato_nao_suportado'),
    );
  }
  if (formato != FormatoImagem.heic) {
    final dims = dimensoesImagem(bytes);
    if (dims != null && dims.$1 * dims.$2 <= maxPixelsFoto) {
      return FotoPreparada(
        bytes: bytes,
        mime: 'image/${formato.name}',
        convertida: false,
      );
    }
  }
  final jpeg = await conversor.paraJpeg(bytes, maxPixels: maxPixelsFoto);
  if (jpeg == null) {
    if (formato == FormatoImagem.heic) {
      throw const ErroApp('formato_heic', mensagemHeic);
    }
    throw ErroApp(
      'imagem_grande_demais',
      mensagemDoCodigo('imagem_grande_demais'),
    );
  }
  return FotoPreparada(bytes: jpeg, mime: 'image/jpeg', convertida: true);
}

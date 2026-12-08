export '../../../nucleo/formatacao.dart' show formatarTelefoneBr;

/// Celular brasileiro em E.164 (`+55` + DDD + 9 dígitos começando com 9), ou `null` se não for
/// um celular válido. Aceita máscara, espaços, `+55`/`55` e o zero na frente do DDD.
/// Recusa antes de gastar SMS (Review Focus 2).
String? normalizarTelefoneBr(String entrada) {
  if (RegExp(r'[^0-9+()\s.\-]').hasMatch(entrada)) return null;
  var digitos = entrada.replaceAll(RegExp(r'\D'), '');
  if (digitos.length == 13 && digitos.startsWith('55')) {
    digitos = digitos.substring(2);
  } else if (digitos.length == 12 && digitos.startsWith('0')) {
    digitos = digitos.substring(1);
  }
  if (!RegExp(r'^[1-9][1-9]9\d{8}$').hasMatch(digitos)) return null;
  return '+55$digitos';
}

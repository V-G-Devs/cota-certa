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

/// `+5569999990002` → `(69) 99999-0002`. Entrada que não é celular brasileiro volta como está.
String formatarTelefoneBr(String e164) {
  final d = e164.replaceAll(RegExp(r'\D'), '');
  final local = d.length == 13 && d.startsWith('55') ? d.substring(2) : d;
  if (local.length != 11) return e164;
  return '(${local.substring(0, 2)}) ${local.substring(2, 7)}-${local.substring(7)}';
}

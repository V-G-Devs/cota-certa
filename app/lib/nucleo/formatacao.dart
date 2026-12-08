/// Formata centavos inteiros como reais (`R$ 1.234,56`), sem passar por `double`.
String formatarCentavos(int centavos) {
  final negativo = centavos < 0;
  final absoluto = negativo ? -centavos : centavos;
  final reais = (absoluto ~/ 100).toString();
  final resto = (absoluto % 100).toString().padLeft(2, '0');

  final milhares = StringBuffer();
  for (var i = 0; i < reais.length; i++) {
    if (i > 0 && (reais.length - i) % 3 == 0) milhares.write('.');
    milhares.write(reais[i]);
  }
  return '${negativo ? '-' : ''}R\$ $milhares,$resto';
}

/// Formata um instante como `dd/MM HH:mm` no horário de São Paulo.
///
/// Suposição: o Brasil não tem horário de verão desde 2019 (UTC−3 fixo). Se voltar,
/// trocar por `package:timezone` com `America/Sao_Paulo` sem mudar a assinatura.
String formatarDataHora(DateTime instante) {
  final sp = instante.toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(sp.day)}/${dois(sp.month)} ${dois(sp.hour)}:${dois(sp.minute)}';
}

/// Formata um instante como `dd/MM/aaaa` no horário de São Paulo (mesma suposição de UTC−3).
String formatarData(DateTime instante) {
  final sp = instante.toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(sp.day)}/${dois(sp.month)}/${sp.year}';
}

/// Converte texto em reais (`25,00` ou `25.50` ou `25`) para centavos inteiros.
int? lerCentavos(String texto) {
  final limpo = texto.trim().replaceAll('R\$', '').replaceAll(' ', '');
  if (limpo.isEmpty) return null;
  final normalizado = limpo.contains(',')
      ? limpo.replaceAll('.', '').replaceFirst(',', '.')
      : limpo;
  final partes = normalizado.split('.');
  if (partes.length > 2) return null;
  final reais = int.tryParse(partes[0].isEmpty ? '0' : partes[0]);
  if (reais == null || reais < 0) return null;
  var centavos = 0;
  if (partes.length == 2) {
    final frac = partes[1];
    if (frac.length > 2) return null;
    final parsed = int.tryParse(frac.padRight(2, '0'));
    if (parsed == null || parsed < 0) return null;
    centavos = parsed;
  }
  return reais * 100 + centavos;
}

/// "1 jogo", "3 jogos" (PGX-455).
String plural(int n, String singular, String pluralForma) => '$n ${n == 1 ? singular : pluralForma}';

/// `+5569999990002` → `(69) 99999-0002`. Entrada que não é celular brasileiro volta como está.
/// PGX-472: formatador comum (Perfil, Pedidos e Pessoas).
String formatarTelefoneBr(String e164) {
  final d = e164.replaceAll(RegExp(r'\D'), '');
  final local = d.length == 13 && d.startsWith('55') ? d.substring(2) : d;
  if (local.length != 11) return e164;
  return '(${local.substring(0, 2)}) ${local.substring(2, 7)}-${local.substring(7)}';
}

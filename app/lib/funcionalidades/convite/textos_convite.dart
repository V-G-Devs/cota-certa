import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../nucleo/formatacao.dart';

/// Endereço público do app (link do convite). Trocado por `--dart-define=URL_PUBLICA=...`.
const urlPublica = String.fromEnvironment('URL_PUBLICA', defaultValue: 'https://cotacerta.app');

/// Link do convite de participação: `<URL_PUBLICA>/b/<codigo>`.
String linkConvite(String codigo) => '$urlPublica/b/$codigo';

/// Convite inicial para o grupo (02-frontend §4.2, D-04). Termina sempre no bloco fixo.
String textoConvite({
  required String nomeBolao,
  required int cotaCt,
  required int totalCotas,
  required int maxPorPessoa,
  required DateTime fechaEm,
  required String link,
  required String organizador,
}) =>
    'Bolão da Mega da Virada: $nomeBolao. Cada cota custa ${formatarCentavos(cotaCt)}, '
    'são $totalCotas cotas (até $maxPorPessoa por pessoa).\n\n'
    '1. Reserve sua cota no link.\n'
    '2. Pague por Pix direto pra mim.\n'
    '3. Acompanhe quem pagou, os jogos e a foto dos bilhetes.\n\n'
    'Prazo: ${formatarDataHora(fechaEm)}.\n'
    '$link\n\n'
    'Organização: $organizador.\n'
    'O app só organiza. O pagamento é direto comigo. Só participe se conhecer quem organiza.';

Future<bool> _abrirExterno(Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);
Future<void> _copiar(String t) => Clipboard.setData(ClipboardData(text: t));

/// Abre o WhatsApp (`wa.me`) com o [texto]. Sem como abrir, copia o texto para colar.
Future<void> compartilharNoWhatsApp(
  String texto, {
  Future<bool> Function(Uri) abrir = _abrirExterno,
  Future<void> Function(String) copiar = _copiar,
}) async {
  final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}');
  var abriu = false;
  try {
    abriu = await abrir(uri);
  } catch (_) {
    abriu = false;
  }
  if (!abriu) await copiar(texto);
}

/// Compartilhar no WhatsApp como dependência (as telas de gestão usam; o teste troca por um falso).
final compartilharWhatsAppProvider = Provider<Future<void> Function(String texto)>((ref) => compartilharNoWhatsApp);

/// Convite de co-organização (F05.8): `<URL_PUBLICA>/co-organizador/<token>`.
String linkCoorganizacao(String token) => '$urlPublica/co-organizador/$token';

String textoConviteCoorganizador({required String nomeBolao, required String link}) =>
    'Oi, quer ser co-organizador do $nomeBolao no Cota Certa? Você vai poder fotografar os bilhetes '
    'e ajudar no registro. Aceite aqui: $link';

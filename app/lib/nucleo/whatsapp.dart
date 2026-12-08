import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abre um link fora do app (WhatsApp, navegador). Devolve false se não abriu.
/// Provider para os testes trocarem o abridor.
final abrirLinkExternoProvider = Provider<Future<bool> Function(Uri)>(
  (_) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Gera link `wa.me` com texto codificado (percent-encoding) e telefone opcional só em dígitos.
/// Usado em D05 (cobrar no grupo), D06 (confirmar troca de chave) e F14 (avisos).
Uri linkWhatsApp(String texto, {String? telefone}) {
  final digitos = telefone == null ? '' : telefone.replaceAll(RegExp(r'\D'), '');
  final codificado = Uri.encodeComponent(texto);
  return Uri.parse('https://wa.me/$digitos?text=$codificado');
}

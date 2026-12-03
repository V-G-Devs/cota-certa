/// Gera link `wa.me` com texto codificado (percent-encoding) e telefone opcional só em dígitos.
/// Usado em D05 (cobrar no grupo), D06 (confirmar troca de chave) e F14 (avisos).
Uri linkWhatsApp(String texto, {String? telefone}) {
  final digitos = telefone == null ? '' : telefone.replaceAll(RegExp(r'\D'), '');
  final codificado = Uri.encodeComponent(texto);
  return Uri.parse('https://wa.me/$digitos?text=$codificado');
}

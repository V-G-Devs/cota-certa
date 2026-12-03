/// Rotas abertas sem login. Outras fases com rota pública acrescentam aqui.
const rotasPublicas = {'/', '/onboarding', '/entrar', '/entrar/codigo', '/verificar', '/privacidade/excluir-conta'};
const _prefixosPublicos = ['/b/', '/v/'];

bool ehRotaPublica(String caminho) =>
    rotasPublicas.contains(caminho) || _prefixosPublicos.any(caminho.startsWith);

/// Rotas que quem nunca aceitou os termos ainda pode abrir (L-63: leitura, conta e exclusão).
bool _isentaDeAceite(String caminho) =>
    ehRotaPublica(caminho) ||
    caminho == '/conta/termos' ||
    caminho == '/perfil' ||
    caminho.startsWith('/privacidade/');

/// Só caminho interno que começa com uma `/` (Review Focus 1). Qualquer outra coisa vira `/inicio`.
String destinoSeguro(String? redirectTo) {
  const padrao = '/inicio';
  final r = redirectTo;
  if (r == null || r.isEmpty) return padrao;
  if (!r.startsWith('/') || r.startsWith('//')) return padrao;
  if (r.contains(r'\') || RegExp(r'[\x00-\x20\x7f]').hasMatch(r)) return padrao;
  final uri = Uri.tryParse(r);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return padrao;
  if (uri.path == '/entrar' || uri.path.startsWith('/entrar/')) return padrao;
  return r;
}

String _codificar(Uri destino) => Uri.encodeComponent(destino.toString());

/// Para onde o go_router manda cada rota (02-frontend §5.4). `null` = segue.
/// [nuncaAceitou] nulo = conta ainda carregando (não redireciona por aceite).
String? decidirRedirecionamento({required Uri destino, required bool logado, required bool? nuncaAceitou}) {
  final caminho = destino.path.isEmpty ? '/' : destino.path;
  if (!logado) {
    return ehRotaPublica(caminho) ? null : '/entrar?redirectTo=${_codificar(destino)}';
  }
  if (caminho == '/entrar' || caminho == '/entrar/codigo') {
    if (destino.queryParameters['reautenticar'] == '1') return null;
    return destinoSeguro(destino.queryParameters['redirectTo']);
  }
  if (nuncaAceitou == true && !_isentaDeAceite(caminho)) {
    return '/conta/termos?redirectTo=${_codificar(destino)}';
  }
  return null;
}

/// PGX-433: rótulos dos valores internos (enums do banco) que aparecem na tela. O banco guarda
/// tudo sem acento (`bolao_criado`, `provisorio`); a tela mostra "Bolão criado", "provisório".
library;

/// Rótulos escritos à mão, quando a regra geral não basta.
const _eventos = {
  'chave_pix_definida': 'Chave Pix definida',
  'chave_premio_salva': 'Chave Pix do prêmio salva',
  'pix_teste_gerado': 'Pix de teste gerado',
  'cota_cadastrada_pelo_organizador': 'Cota cadastrada pelo organizador',
  'coorganizacao_convidada': 'Co-organização convidada',
  'coorganizador_definido': 'Co-organizador definido',
  'coorganizador_removido': 'Co-organizador removido',
  'fila_saida': 'Saída da fila',
  'selo_impossivel_sem_jogos': 'Selo impossível sem jogos',
};

/// Palavras que o banco grava sem acento.
const _acentos = {
  'bolao': 'bolão',
  'nao': 'não',
  'concluido': 'concluído',
  'sugestao': 'sugestão',
  'aprovacao': 'aprovação',
  'devolucao': 'devolução',
  'conciliacao': 'conciliação',
  'verificacao': 'verificação',
  'premio': 'prêmio',
  'pix': 'Pix',
  'transferencia': 'transferência',
  'desistencia': 'desistência',
  'ocorrencia': 'ocorrência',
  'suspensao': 'suspensão',
  'provisorio': 'provisório',
  'automatico': 'automático',
};

/// `bolao_criado` → "Bolão criado". Tipo novo, ainda sem rótulo, sai pela regra geral.
String rotuloEvento(String tipo) {
  final pronto = _eventos[tipo];
  if (pronto != null) return pronto;
  final texto = tipo.split('_').where((p) => p.isNotEmpty).map((p) => _acentos[p] ?? p).join(' ');
  return texto.isEmpty ? tipo : '${texto[0].toUpperCase()}${texto.substring(1)}';
}

/// Tipo da chave Pix como a pessoa fala: "e-mail", "CPF".
String rotuloTipoChave(String tipo) => switch (tipo) {
  'email' => 'e-mail',
  'celular' || 'telefone' => 'celular',
  'cpf' => 'CPF',
  'cnpj' => 'CNPJ',
  'aleatoria' || 'evp' => 'chave aleatória',
  _ => tipo,
};

/// `quina` → "Quina".
String rotuloFaixa(String faixa) => switch (faixa) {
  'sena' => 'Sena',
  'quina' => 'Quina',
  'quadra' => 'Quadra',
  _ => faixa.isEmpty ? faixa : '${faixa[0].toUpperCase()}${faixa.substring(1)}',
};

/// Estado da versão do resultado (`provisorio`, `oficial`...).
String rotuloEstadoResultado(String estado) => _acentos[estado] ?? estado;

/// Origem do resultado (`automatico`, `manual`).
String rotuloOrigemResultado(String origem) => _acentos[origem] ?? origem;

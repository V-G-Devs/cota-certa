/// Hash anterior do primeiro evento de cada bolão (32 bytes zero), como em `registrar_evento`.
final hashInicialHex = '0' * 64;

/// Confere o encadeamento da auditoria nos eventos que o membro carregou (`ler_historico`, em
/// ordem decrescente de `seq`): `seq` sem lacunas, cada `hash_anterior_hex` igual ao `hash_hex`
/// do evento anterior e o evento 1 partindo do hash inicial. O conteúdo canônico completo não é
/// público (tem o id do ator), então o membro confere os elos; o banco confere o conteúdo
/// (`interno.primeira_quebra_cadeia`). Devolve o `seq` do primeiro elo que não confere, ou `null`.
int? primeiroEloQuebrado(List<Map<String, dynamic>> eventos) {
  for (var i = eventos.length - 1; i >= 0; i--) {
    final evento = eventos[i];
    final seq = evento['seq'] as int;
    final anterior = evento['hash_anterior_hex'] as String?;
    if (i == eventos.length - 1) {
      if (seq == 1 && anterior != hashInicialHex) return seq;
      continue;
    }
    final antes = eventos[i + 1];
    if (antes['seq'] != seq - 1 || antes['hash_hex'] != anterior) return seq;
  }
  return null;
}

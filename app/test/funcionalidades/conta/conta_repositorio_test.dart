import 'package:cota_certa/funcionalidades/conta/dados/conta_repositorio.dart';
import 'package:cota_certa/funcionalidades/conta/dados/modelos.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// RPC falsa: devolve a resposta por nome e guarda as chamadas.
class RpcFalsa {
  final Map<String, dynamic Function(Map<String, dynamic>)> respostas;
  final chamadas = <(String, Map<String, dynamic>)>[];
  RpcFalsa(this.respostas);
  Future<dynamic> call(String nome, Map<String, dynamic> params) async {
    chamadas.add((nome, params));
    return respostas[nome]!(params);
  }
}

const _conta = {
  'perfil_id': 'p1',
  'nome': 'Bruno Lima',
  'nome_curto': 'Bruno L.',
  'telefone': '+5569999990002',
  'verificado_em': '2026-12-26T13:00:00+00:00',
  'revisao': 3,
  'status': 'ativo',
  'aceites_pendentes': true,
  'ja_aceitou': false,
  'pedido_privacidade': null,
};

void main() {
  test('lerMinhaConta converte o JSON de ler_minha_conta', () async {
    final repo = ContaRepositorio(RpcFalsa({'ler_minha_conta': (_) => _conta}).call);
    final c = await repo.lerMinhaConta();
    expect(c.perfilId, 'p1');
    expect(c.telefoneE164, '+5569999990002');
    expect(c.aceitesPendentes, isTrue);
    expect(c.jaAceitou, isFalse);
    expect(c.revisao, 3);
    expect(c.nomeCurto, 'Bruno L.');
    expect(c.pedidoPrivacidade, isNull);
  });

  test('pedido de privacidade ativo vem no resumo', () async {
    final repo = ContaRepositorio(RpcFalsa({
      'ler_minha_conta': (_) => {
            ..._conta,
            'pedido_privacidade': {
              'protocolo': 'PRV-7K2M-9QXA',
              'estado': 'agendado',
              'prazo_em': '2027-01-25T13:00:00+00:00',
              'liberacao_prevista': '2027-03-31T23:00:00+00:00',
            },
          },
    }).call);
    final p = (await repo.lerMinhaConta()).pedidoPrivacidade!;
    expect(p.protocolo, 'PRV-7K2M-9QXA');
    expect(p.estado, 'agendado');
    expect(p.liberacaoPrevista, DateTime.utc(2027, 3, 31, 23));
  });

  test('P0001 revisao_conflito vira ErroApp traduzido', () async {
    final repo = ContaRepositorio(RpcFalsa({
      'atualizar_perfil': (_) => throw const PostgrestException(message: 'revisao_conflito', code: 'P0001'),
    }).call);
    await expectLater(
      repo.atualizarPerfil(nome: 'Bruno', revisao: 1),
      throwsA(isA<ErroApp>()
          .having((e) => e.codigo, 'codigo', 'revisao_conflito')
          .having((e) => e.mensagem, 'mensagem', 'Seus dados mudaram em outro aparelho. Confira e salve de novo.')),
    );
  });

  test('atualizarPerfil e registrarAceites mandam os parâmetros da RPC', () async {
    final rpc = RpcFalsa({'atualizar_perfil': (_) => _conta, 'registrar_aceites_conta': (_) => {'aceites': []}});
    final repo = ContaRepositorio(rpc.call);
    await repo.atualizarPerfil(nome: 'Bruno Lima', nomeCurto: null, revisao: 3);
    await repo.registrarAceites(versoes: {'termos_uso': 1, 'politica_privacidade': 1}, declarou18: true);
    expect(rpc.chamadas[0].$1, 'atualizar_perfil');
    expect(rpc.chamadas[0].$2, {'p_nome': 'Bruno Lima', 'p_nome_curto': null, 'p_revisao': 3});
    expect(rpc.chamadas[1].$1, 'registrar_aceites_conta');
    expect(rpc.chamadas[1].$2, {
      'p_versoes': {'termos_uso': 1, 'politica_privacidade': 1},
      'p_declarou_18': true,
    });
  });

  test('documentos vigentes, impedimentos e pedido de exclusão', () async {
    final repo = ContaRepositorio(RpcFalsa({
      'ler_documentos_vigentes': (_) => [
            {'tipo': 'politica_privacidade', 'versao': 1, 'titulo': 'Política de privacidade', 'conteudo': 'p', 'hash_hex': 'ab', 'aceito': false},
            {'tipo': 'termos_uso', 'versao': 2, 'titulo': 'Termos de uso', 'conteudo': 't', 'hash_hex': 'cd', 'aceito': true},
          ],
      'consultar_impedimentos_exclusao': (_) => {
            'impedimentos': [
              {'bolao_id': 'b1', 'bolao_nome': 'Bolão da Firma 2026', 'motivo': 'organiza_bolao_em_andamento', 'liberacao_prevista': '2027-03-31T23:00:00+00:00'},
            ],
            'apaga_agora': ['nome'],
            'retido': ['historico_dos_boloes'],
            'pedido_ativo': {'protocolo': 'PRV-AAAA-BBBB', 'estado': 'solicitado'},
          },
      'solicitar_exclusao': (p) => {
            'protocolo': 'PRV-7K2M-9QXA',
            'recibo': 'R' * 24,
            'estado': 'solicitado',
            'prazo_em': '2027-01-25T13:00:00+00:00',
            'liberacao_prevista': null,
          },
      'ler_recursos_login': (_) => {'otp_whatsapp': true},
    }).call);
    final docs = await repo.lerDocumentosVigentes();
    expect(docs.map((d) => (d.tipo, d.versao, d.aceito)), [('politica_privacidade', 1, false), ('termos_uso', 2, true)]);
    final imp = await repo.consultarImpedimentos();
    expect(imp.impedimentos.single.bolaoNome, 'Bolão da Firma 2026');
    expect(imp.impedimentos.single.motivo, 'organiza_bolao_em_andamento');
    expect(imp.pedidoAtivo!.protocolo, 'PRV-AAAA-BBBB');
    final p = await repo.solicitarExclusao(chave: 'chave-1234');
    expect(p.recibo, 'R' * 24);
    expect(p.liberacaoPrevista, isNull);
    expect((await repo.lerRecursosLogin()).otpWhatsapp, isTrue);
  });

  test('reemitirRecibo chama a RPC sem parâmetros e devolve o recibo novo', () async {
    final rpc = RpcFalsa({
      'reemitir_recibo_exclusao': (_) => {
            'protocolo': 'PRV-7K2M-9QXA',
            'recibo': 'N' * 24,
            'estado': 'agendado',
            'prazo_em': '2027-01-25T13:00:00+00:00',
            'liberacao_prevista': '2027-03-31T23:00:00+00:00',
          },
    });
    final p = await ContaRepositorio(rpc.call).reemitirRecibo();
    expect(rpc.chamadas.single.$1, 'reemitir_recibo_exclusao');
    expect(rpc.chamadas.single.$2, isEmpty);
    expect(p.recibo, 'N' * 24);
    expect(p.estado, 'agendado');
  });

  test('consultarPedido traduz o campo erro (consulta pública não lança no banco)', () async {
    final repo = ContaRepositorio(RpcFalsa({
      'consultar_pedido_privacidade': (p) => p['p_recibo'] == 'certo'
          ? {'protocolo': 'PRV-7K2M-9QXA', 'estado': 'agendado', 'confirmado_em': '2026-12-26T13:00:00Z', 'prazo_em': '2027-01-25T13:00:00Z', 'liberacao_prevista': '2027-03-31T23:00:00Z', 'concluido_em': null}
          : {'erro': 'muitas_tentativas'},
    }).call);
    final ok = await repo.consultarPedido(protocolo: 'PRV-7K2M-9QXA', recibo: 'certo');
    expect(ok.estado, 'agendado');
    await expectLater(
      repo.consultarPedido(protocolo: 'PRV-7K2M-9QXA', recibo: 'x'),
      throwsA(isA<ErroApp>().having((e) => e.mensagem, 'mensagem', 'Muitas tentativas. Tente de novo em uma hora.')),
    );
  });

  test('falha de rede nos recursos do login desliga o WhatsApp', () async {
    final repo = ContaRepositorio(RpcFalsa({'ler_recursos_login': (_) => throw Exception('rede')}).call);
    expect((await repo.lerRecursosLogin()).otpWhatsapp, isFalse);
  });

  test('modelos: PedidoResumo de JSON sem datas opcionais', () {
    final p = PedidoResumo.deJson({'protocolo': 'PRV-1', 'estado': 'solicitado'});
    expect(p.prazoEm, isNull);
    expect(p.concluidoEm, isNull);
  });
}

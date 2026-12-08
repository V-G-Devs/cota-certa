import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'funcionalidades/abacatepay/telas/tela_conectar_abacatepay.dart';
import 'funcionalidades/auth/estado/redirecionamento.dart';
import 'funcionalidades/auth/estado/sessao.dart';
import 'funcionalidades/auth/telas/codigo_tela.dart';
import 'funcionalidades/auth/telas/entrar_tela.dart';
import 'funcionalidades/auth/telas/onboarding_tela.dart';
import 'funcionalidades/auth/telas/splash_tela.dart';
import 'funcionalidades/avisos/telas/tela_avisos.dart';
import 'funcionalidades/carteira/telas/tela_carteira.dart';
import 'funcionalidades/conta/estado/minha_conta.dart';
import 'funcionalidades/conta/telas/excluir_conta_tela.dart';
import 'funcionalidades/conta/telas/minha_conta_tela.dart';
import 'funcionalidades/conta/telas/termos_tela.dart';
import 'funcionalidades/convite/telas/c02_convite_tela.dart';
import 'funcionalidades/convite/telas/c03_reservar_tela.dart';
import 'funcionalidades/criar_bolao/telas/b01_nome_tela.dart';
import 'funcionalidades/criar_bolao/telas/b02_cotas_tela.dart';
import 'funcionalidades/criar_bolao/telas/b03_pagamento_tela.dart';
import 'funcionalidades/criar_bolao/telas/b05_combinados_tela.dart';
import 'funcionalidades/criar_bolao/telas/b06_publicado_tela.dart';
import 'funcionalidades/denuncia/telas/tela_denuncia.dart';
import 'funcionalidades/devolucoes/telas/tela_devolucoes.dart';
import 'funcionalidades/fechamento/telas/tela_cancelar_bolao.dart';
import 'funcionalidades/fechamento/telas/tela_conciliacao.dart';
import 'funcionalidades/fotos/telas/tela_captura_foto.dart';
import 'funcionalidades/rateio/telas/tela_g03_rateio.dart';
import 'funcionalidades/rateio/telas/tela_g04_pagar_premios.dart';
import 'funcionalidades/rateio/telas/tela_g05_meu_premio.dart';
import 'funcionalidades/rateio/telas/tela_g06_encerrado.dart';
import 'funcionalidades/resultado/telas/tela_g01_contagem.dart';
import 'funcionalidades/resultado/telas/tela_g02_resultado.dart';
import 'funcionalidades/registro/telas/tela_folha_digitacao.dart';
import 'funcionalidades/registro/telas/tela_folha_pdf.dart';
import 'funcionalidades/registro/telas/tela_folha_volante.dart';
import 'funcionalidades/registro/telas/tela_nao_registrados.dart';
import 'funcionalidades/fechamento/telas/tela_fechamento.dart';
import 'funcionalidades/fechamento/telas/tela_lista_selada.dart';
import 'funcionalidades/gestao_bolao/telas/aceitar_coorganizacao_tela.dart';
import 'funcionalidades/gestao_bolao/telas/cadastro_manual_tela.dart';
import 'funcionalidades/gestao_bolao/telas/coorganizador_tela.dart';
import 'funcionalidades/gestao_bolao/telas/pedidos_tela.dart';
import 'funcionalidades/inicio/telas/inicio_tela.dart';
import 'funcionalidades/numeros/telas/tela_sugerir.dart';
import 'funcionalidades/pagamentos/telas/tela_alerta_chave.dart';
import 'funcionalidades/pagamentos/telas/tela_cobrar_grupo.dart';
import 'funcionalidades/pagamentos/telas/tela_pessoas.dart';
import 'funcionalidades/pagamentos/telas/tela_pix_simples.dart';
import 'funcionalidades/pagamentos/telas/tela_trocar_chave_pix.dart';
import 'funcionalidades/painel/telas/a06_painel_tela.dart';
import 'funcionalidades/transparencia/telas/tela_f04_transparencia.dart';
import 'funcionalidades/verificacao/telas/tela_f05_verificacao.dart';
import 'nucleo/tela_nao_encontrada.dart';

/// Avisa o go_router para reavaliar o redirecionamento.
class _Reavaliar extends ChangeNotifier {
  void avisar() => notifyListeners();
}

/// Passos 2 a 4 do assistente precisam do rascunho; sem ele, volta ao passo 1.
String? _exigeRascunho(GoRouterState state) =>
    (state.uri.queryParameters['rascunho'] ?? '').isEmpty ? '/bolao/novo/nome' : null;

/// Rotas do app. Cada fase acrescenta as suas (02-frontend.md §2).
final rotasProvider = Provider<GoRouter>((ref) {
  final reavaliar = _Reavaliar();
  ref.listen(sessaoProvider, (_, _) => reavaliar.avisar());
  ref.listen(minhaContaProvider, (_, _) => reavaliar.avisar());

  // PGX-415: na Web, push também muda o endereço, e recarregar mantém a tela.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final rotas = GoRouter(
    initialLocation: '/',
    refreshListenable: reavaliar,
    redirect: (context, state) {
      // Rota que não existe vai direto para a página não encontrada, com ou sem login.
      if (state.fullPath == null || state.fullPath!.isEmpty) return null;
      // A04 decide o destino depois do login (termos pendentes ou redirectTo); o router não
      // tira a pessoa dali enquanto o fluxo de login está aberto.
      if (state.uri.path == '/entrar/codigo' && ref.read(fluxoLoginProvider) != null) return null;
      final logado = ref.read(sessaoProvider) != null;
      final conta = ref.read(minhaContaProvider).value;
      return decidirRedirecionamento(
        destino: state.uri,
        logado: logado,
        nuncaAceitou: conta == null ? null : !conta.jaAceitou,
      );
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashTela()),
      GoRoute(path: '/onboarding', builder: (context, state) => const OnboardingTela()),
      GoRoute(
        path: '/entrar',
        builder: (context, state) => EntrarTela(
          redirectTo: state.uri.queryParameters['redirectTo'],
          reautenticar: state.uri.queryParameters['reautenticar'] == '1',
        ),
      ),
      GoRoute(path: '/entrar/codigo', builder: (context, state) => const CodigoTela()),
      GoRoute(
        path: '/verificar',
        builder: (context, state) => TelaF05Verificacao(seloInicial: state.uri.queryParameters['selo']),
      ),
      GoRoute(
        path: '/v/:codigo',
        builder: (context, state) => TelaF05Verificacao(
          key: ValueKey(state.pathParameters['codigo']),
          codigo: state.pathParameters['codigo'],
        ),
      ),
      GoRoute(path: '/inicio', builder: (context, state) => const InicioTela()),
      GoRoute(path: '/avisos', builder: (context, state) => const TelaAvisos()),
      GoRoute(path: '/bilhetes', builder: (context, state) => const TelaCarteira()),
      GoRoute(path: '/perfil', builder: (context, state) => const MinhaContaTela()),
      GoRoute(path: '/config/abacatepay', builder: (context, state) => const TelaConectarAbacatePay()),
      GoRoute(
        path: '/conta/termos',
        builder: (context, state) => TermosTela(
          redirectTo: state.uri.queryParameters['redirectTo'],
          modoLeitura: state.uri.queryParameters['modo'] == 'leitura',
        ),
      ),
      GoRoute(path: '/privacidade/excluir-conta', builder: (context, state) => const ExcluirContaTela()),
      // F04: assistente de criação. Sem `rascunho`, só B01 abre (cria o rascunho).
      GoRoute(
        path: '/bolao/novo/nome',
        builder: (context, state) => B01NomeTela(rascunhoId: state.uri.queryParameters['rascunho']),
      ),
      GoRoute(
        path: '/bolao/novo/cotas',
        redirect: (context, state) => _exigeRascunho(state),
        builder: (context, state) => B02CotasTela(rascunhoId: state.uri.queryParameters['rascunho']!),
      ),
      GoRoute(
        path: '/bolao/novo/pagamento',
        redirect: (context, state) => _exigeRascunho(state),
        builder: (context, state) => B03PagamentoTela(rascunhoId: state.uri.queryParameters['rascunho']!),
      ),
      GoRoute(
        path: '/bolao/novo/combinados',
        redirect: (context, state) => _exigeRascunho(state),
        builder: (context, state) => B05CombinadosTela(rascunhoId: state.uri.queryParameters['rascunho']!),
      ),
      GoRoute(
        path: '/bolao/:id/publicado',
        builder: (context, state) => B06PublicadoTela(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id',
        builder: (context, state) => A06PainelTela(bolaoId: state.pathParameters['id']!),
      ),
      for (final (segmento, secao) in [
        ('transparencia', SecaoF04.topo),
        ('caixa', SecaoF04.caixa),
        ('historico', SecaoF04.historico),
      ])
        GoRoute(
          path: '/bolao/:id/$segmento',
          builder: (context, state) => TelaF04Transparencia(
            key: ValueKey((state.pathParameters['id'], secao)),
            bolaoId: state.pathParameters['id']!,
            secao: secao,
          ),
        ),
      // F05: gestão mínima do organizador (D-13.23). O servidor recusa quem não é organizador.
      GoRoute(
        path: '/bolao/:id/pedidos',
        builder: (context, state) => PedidosTela(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/pessoas/manual',
        builder: (context, state) => CadastroManualTela(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/co-organizador',
        builder: (context, state) => CoorganizadorTela(bolaoId: state.pathParameters['id']!),
      ),
      // F06: pagamentos (modo simples).
      GoRoute(
        path: '/bolao/:id/pix/:reservaId',
        builder: (context, state) => TelaPixSimples(
          bolaoId: state.pathParameters['id']!,
          reservaId: state.pathParameters['reservaId']!,
        ),
      ),
      GoRoute(
        path: '/bolao/:id/pessoas',
        builder: (context, state) => TelaPessoas(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/cobrar',
        builder: (context, state) => TelaCobrarGrupo(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/alerta-chave',
        // Só o id da reserva vem do link; chave, recebedor e data vêm do servidor (anti-golpe).
        builder: (context, state) => TelaAlertaChave(
          bolaoId: state.pathParameters['id']!,
          reservaId: state.uri.queryParameters['reservaId'],
        ),
      ),
      GoRoute(
        path: '/bolao/:id/chave-pix',
        builder: (context, state) => TelaTrocarChavePix(
          bolaoId: state.pathParameters['id']!,
          bloqueada: state.uri.queryParameters['bloqueada'] == '1',
        ),
      ),
      // F07: sugestões de números (E01).
      GoRoute(
        path: '/bolao/:id/sugerir',
        builder: (context, state) => TelaSugerir(bolaoId: state.pathParameters['id']!),
      ),
      // F08: fechamento, montagem e selo (E02, E03, X14, X15, cancelar).
      GoRoute(
        path: '/bolao/:id/fechamento',
        builder: (context, state) => TelaFechamento(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/selado',
        builder: (context, state) => TelaListaSelada(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/conciliacao',
        builder: (context, state) => TelaConciliacao(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/devolucoes',
        builder: (context, state) => TelaDevolucoes(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/cancelar',
        builder: (context, state) => TelaCancelarBolao(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/registro/volante',
        builder: (context, state) => TelaFolhaVolante(
          bolaoId: state.pathParameters['id']!,
          ordemInicial: int.tryParse(state.uri.queryParameters['jogo'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/bolao/:id/registro/digitacao',
        builder: (context, state) => TelaFolhaDigitacao(
          bolaoId: state.pathParameters['id']!,
          ordemInicial: int.tryParse(state.uri.queryParameters['jogo'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/bolao/:id/registro/pdf',
        builder: (context, state) => TelaFolhaPdf(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/registro/nao-registrados',
        builder: (context, state) => TelaNaoRegistrados(bolaoId: state.pathParameters['id']!),
      ),
      // F10: fotos e evidência (F03).
      GoRoute(
        path: '/bolao/:id/fotos/capturar',
        builder: (context, state) => TelaCapturaFoto(bolaoId: state.pathParameters['id']!),
      ),
      // F11: resultado e conferência (G01, G02).
      GoRoute(
        path: '/bolao/:id/contagem',
        builder: (context, state) => TelaG01Contagem(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/resultado',
        builder: (context, state) => TelaG02Resultado(bolaoId: state.pathParameters['id']!),
      ),
      // F12: divisão do prêmio.
      GoRoute(
        path: '/bolao/:id/rateio',
        builder: (context, state) => TelaG03Rateio(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/pagar-premios',
        builder: (context, state) => TelaG04PagarPremios(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/meu-premio',
        builder: (context, state) => TelaG05MeuPremio(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/encerrado',
        builder: (context, state) =>
            TelaG06Encerrado(bolaoId: state.pathParameters['id']!),
      ),
      // F15: apoio e equipe (X20 denúncia).
      GoRoute(
        path: '/bolao/:id/denuncia',
        builder: (context, state) => TelaDenuncia(
          bolaoId: state.pathParameters['id']!,
          tipoInicial: state.uri.queryParameters['tipo'],
        ),
      ),
      GoRoute(
        path: '/co-organizador/:token',
        builder: (context, state) => AceitarCoorganizacaoTela(token: state.pathParameters['token']!.toUpperCase()),
      ),
      // F05: convite público (sem login; /b/ é prefixo público em redirecionamento.dart).
      GoRoute(
        path: '/b/:codigo',
        builder: (context, state) => C02ConviteTela(codigo: state.pathParameters['codigo']!.toUpperCase()),
      ),
      GoRoute(
        path: '/b/:codigo/reservar',
        builder: (context, state) => C03ReservarTela(codigo: state.pathParameters['codigo']!.toUpperCase()),
      ),
    ],
    errorBuilder: (context, state) => const TelaNaoEncontrada(),
  );
  ref.onDispose(() {
    rotas.dispose();
    reavaliar.dispose();
  });
  return rotas;
});

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../avisos/telas/card_mensagem_pronta.dart';
import '../../avisos/textos_whatsapp.dart';
import '../../conta/estado/minha_conta.dart';
import '../../convite/textos_convite.dart';
import '../../fechamento/estado/fechamento_providers.dart';
import '../../gestao_bolao/telas/novo_codigo.dart';
import '../../resultado/estado/resultado_providers.dart';
import '../../resultado/telas/mensagem_resultado.dart';
import '../dados/painel_repositorio.dart';
import '../estado/painel_providers.dart';
import 'menu_bolao.dart';

const _mutedEscuro = Color(0xFFA9BDB5);

/// Relógio injetável para testes do painel (exibe "Fechar e montar jogos" a partir de `fecha_em`).
final painelAgoraProvider = Provider<DateTime>((ref) => DateTime.now().toUtc());

/// A06 Painel do organizador. Só a aba Resumo por enquanto (Pessoas, Jogos e Transparência entram
/// nas fases D, E e F). Recarrega ao voltar ao foco e a cada 30 s enquanto aberto.
class A06PainelTela extends ConsumerStatefulWidget {
  const A06PainelTela({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  ConsumerState<A06PainelTela> createState() => _A06PainelTelaState();
}

class _A06PainelTelaState extends ConsumerState<A06PainelTela> {
  Timer? _timer;
  AppLifecycleListener? _ciclo;

  void _recarregar() => ref.invalidate(painelProvider(widget.bolaoId));

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _recarregar());
    _ciclo = AppLifecycleListener(onResume: _recarregar);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ciclo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painel = ref.watch(painelProvider(widget.bolaoId));
    final p = painel.value;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/inicio'),
        ),
        title: const Text('Painel do organizador', style: TextStyle(fontSize: 16)),
        actions: [
          if (p != null && p.estado != 'rascunho')
            IconButton(
              tooltip: 'Transparência',
              icon: const Icon(Icons.history),
              onPressed: () => context.push('/bolao/${p.id}/transparencia'),
            ),
          if (p != null)
            MenuBolao(
              painel: p,
              itens: [
                ...itensMenuF04(p),
                ...itensMenuF06(p),
                ...itensMenuF05(p, novoCodigo: () => confirmarNovoCodigo(context, ref, p.id)),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: p != null
            ? RefreshIndicator(
                onRefresh: () => ref.refresh(painelProvider(widget.bolaoId).future),
                child: _Resumo(painel: p),
              )
            : painel.hasError
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: FaixaAviso(
                  painel.error is ErroApp ? (painel.error! as ErroApp).mensagem : mensagemDoCodigo('erro_inesperado'),
                  tipo: TipoFaixa.erro,
                  acao: TextButton(onPressed: _recarregar, child: const Text('Tentar novamente')),
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _Resumo extends ConsumerWidget {
  const _Resumo({required this.painel});
  final PainelBolao painel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = painel;
    final papel = p.organizador ? 'Você organiza' : 'Você co-organiza';
    // PGX-452: a X15 precisa de uma entrada fixa enquanto houver saldo a devolver.
    final verDevolucoes = p.organizador && !const {'rascunho', 'aberto', 'cancelado'}.contains(p.estado);
    final aDevolverCt = verDevolucoes
        ? (ref.watch(devolucoesProvider(p.id)).value ?? const [])
            .fold<int>(0, (soma, d) => soma + (d.saldoCt > 0 ? d.saldoCt : 0))
        : 0;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              p.nome,
              style: const TextStyle(
                fontFamily: 'ClashDisplay',
                fontWeight: FontWeight.w600,
                fontSize: 28,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            p.codigo == null ? papel : '$papel · código ${p.codigo}',
            style: const TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: CoresCotaCerta.tinta, borderRadius: BorderRadius.circular(999)),
              child: const Text(
                'Resumo',
                style: TextStyle(color: CoresCotaCerta.nuvem, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: CoresCotaCerta.tinta, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cotas pagas', style: TextStyle(color: _mutedEscuro, fontSize: 13)),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${p.pagas}',
                        style: const TextStyle(fontSize: 44, color: CoresCotaCerta.menta),
                      ),
                      TextSpan(text: ' de ${p.totalCotas}'),
                    ],
                  ),
                  style: const TextStyle(
                    fontFamily: 'ClashDisplay',
                    fontWeight: FontWeight.w600,
                    fontSize: 20,
                    color: CoresCotaCerta.nuvem,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Text(
                      formatarCentavos(p.totalPagoCt),
                      style: const TextStyle(color: CoresCotaCerta.nuvem, fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                    const Text('arrecadados, direto na sua conta', style: TextStyle(color: _mutedEscuro, fontSize: 13)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Contagem('${p.pagas} pagas', const Color(0xFFE1F6EC), const Color(0xFF0A5E43)),
              _Contagem('${p.reservadas} reservadas', const Color(0xFFFCEFC9), const Color(0xFF6B4A00)),
              _Contagem('${p.livres} livres', const Color(0xFFECE8DF), const Color(0xFF4C5A54)),
            ],
          ),
          if (p.pagas + p.reservadas == 0) ...[
            const SizedBox(height: 10),
            const Text('Nenhuma cota reservada ainda', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
          ],
          if (p.estado == 'cancelado') ...[
            const SizedBox(height: 12),
            FaixaAviso(
              'Bolão cancelado',
              tipo: TipoFaixa.erro,
              acao: p.organizador
                  ? TextButton(
                      onPressed: () => context.push('/bolao/${p.id}/devolucoes'),
                      child: const Text('Ver devoluções'),
                    )
                  : null,
            ),
          ],
          const SizedBox(height: 12),
          const FaixaAviso('O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro.'),
          if (p.organizador &&
              p.estado == 'aberto' &&
              !ref.watch(painelAgoraProvider).isBefore(p.fechaEm)) ...[
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('a06-fechar-bolao'),
              onPressed: () async {
                try {
                  await ref.read(fechamentoRepositorioProvider).fechar(p.id);
                  ref.invalidate(painelProvider(p.id));
                  if (context.mounted) {
                    context.go('/bolao/${p.id}/fechamento');
                  }
                } on ErroApp catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensagem)));
                  }
                }
              },
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Fechar e montar jogos'),
            ),
          ],
          if (p.organizador) _SecaoMensagemMarco(painel: p),
          if (p.estado == 'fechado') ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Bolão fechado — confirmação e selo',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    if (p.organizador) ...[
                      FilledButton(
                        onPressed: () => context.push('/bolao/${p.id}/conciliacao'),
                        child: const Text('Confirmar pagos'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    OutlinedButton(
                      onPressed: () => context.push('/bolao/${p.id}/fechamento'),
                      child: const Text('Revisar e selar jogos'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (p.estado == 'montado' || p.estado == 'registrado') ...[
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                title: const Text('Lista de jogos selada'),
                subtitle: const Text('Veja o código público e avise o grupo'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/bolao/${p.id}/selado'),
              ),
            ),
          ],
          // PGX-449: depois do registro, a etapa atual é publicar as fotos antes do sorteio.
          if (p.estado == 'registrado' && p.organizador)
            Card(
              child: ListTile(
                title: const Text('Fotos dos volantes'),
                subtitle: const Text('Publique as fotos antes do sorteio'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/bolao/${p.id}/fotos/capturar'),
              ),
            ),
          if (aDevolverCt > 0)
            Card(
              child: ListTile(
                title: Text('Devoluções pendentes: ${formatarCentavos(aDevolverCt)}'),
                subtitle: const Text('Registre cada Pix devolvido'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/bolao/${p.id}/devolucoes'),
              ),
            ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: const Text('Etapas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          ),
          const SizedBox(height: 8),
          for (final e in p.etapas) _LinhaEtapa(etapa: e),
          if (p.pendencias.isNotEmpty) ...[
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: const Text('Pendências', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            ),
            const SizedBox(height: 8),
            for (final pend in p.pendencias)
              Card(
                child: ListTile(
                  title: Text(pend.titulo),
                  subtitle: pend.detalhe == null ? null : Text(pend.detalhe!),
                  trailing: pend.rota == null ? null : const Icon(Icons.chevron_right),
                  onTap: pend.rota == null ? null : () => context.push(pend.rota!),
                ),
              ),
          ],
          // PGX-453: o convite só faz sentido enquanto o bolão aceita reservas.
          if (p.organizador && p.codigo != null && p.estado == 'aberto') ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('a06-convite'),
              onPressed: () {
                final conta = ref.read(minhaContaProvider).value;
                final nome = (conta?.nomeCurto ?? conta?.nome ?? '').trim();
                compartilharNoWhatsApp(
                  textoConvite(
                    nomeBolao: p.nome,
                    cotaCt: p.cotaCt,
                    totalCotas: p.totalCotas,
                    maxPorPessoa: p.maxPorPessoa,
                    fechaEm: p.fechaEm,
                    link: linkConvite(p.codigo!),
                    organizador: nome.isEmpty ? 'o organizador' : nome,
                  ),
                );
              },
              icon: const Icon(Icons.send, size: 18),
              label: const Text('Enviar convite no WhatsApp'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            ),
            const SizedBox(height: 4),
            Text(
              p.livres == 1 ? '1 cota ainda livre' : '${p.livres} cotas ainda livres',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
            ),
          ],
        ],
      ),
    );
  }
}

class _SecaoMensagemMarco extends ConsumerWidget {
  const _SecaoMensagemMarco({required this.painel});
  final PainelBolao painel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = painel;
    if (!p.organizador) return const SizedBox.shrink();

    final linkPadrao = p.codigo != null ? linkConvite(p.codigo!) : '$urlPublica/bolao/${p.id}/transparencia';
    DadosMarco? dados;

    if (p.estado == 'fechado') {
      final ate =
          p.conciliacaoAte ??
          p.etapas.where((e) => e.chave == 'conciliacao').firstOrNull?.quando;
      dados = DadosMarco(
        estado: p.estado,
        nomeBolao: p.nome,
        link: linkPadrao,
        conciliacaoAte: ate,
      );
    } else if (p.estado == 'montado' || p.estado == 'registrado') {
      final selada = ref.watch(listaSeladaProvider(p.id)).value;
      if (selada != null) {
        dados = DadosMarco(
          estado: p.estado,
          nomeBolao: p.nome,
          link: linkPadrao,
          jogos: selada.jogos.length,
          cotasPagas: p.pagas,
          totalPagoCt: p.totalPagoCt,
          codigoPublico: selada.codigoPublico,
        );
      }
    } else if (p.estado == 'sorteado' || p.estado == 'rateado' || p.estado == 'encerrado') {
      final resultado = ref.watch(resultadoBolaoProvider(p.id)).value;
      final res = resultado?.resultado;
      if (resultado != null && res != null && res.oficial && res.dezenas.isNotEmpty) {
        final faixas = resultado.premiado && resultado.resumo.totalPremios > 0
            ? formatarContagensFaixas(resultado.resumo)
            : 'nenhum jogo premiado';
        dados = DadosMarco(
          estado: p.estado,
          nomeBolao: p.nome,
          link: '$urlPublica/bolao/${p.id}/resultado',
          jogos: resultado.contagem.jogosRegistrados,
          dezenasSorteadas: res.dezenas,
          resumoFaixas: faixas,
        );
      }
    }

    final texto = dados == null ? null : textoDoMarco(dados);
    if (texto == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: CardMensagemPronta(texto: texto),
    );
  }
}

class _Contagem extends StatelessWidget {
  const _Contagem(this.texto, this.fundo, this.cor);
  final String texto;
  final Color fundo;
  final Color cor;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(999)),
    child: Text(
      texto,
      style: TextStyle(color: cor, fontWeight: FontWeight.w700, fontSize: 13),
    ),
  );
}

class _LinhaEtapa extends StatelessWidget {
  const _LinhaEtapa({required this.etapa});
  final EtapaPainel etapa;

  @override
  Widget build(BuildContext context) {
    final quando = etapa.situacao == 'atual'
        ? 'agora'
        : etapa.quando == null
        ? ''
        : formatarDataHora(etapa.quando!);
    final (icone, cor) = switch (etapa.situacao) {
      'feita' => (Icons.check_circle, CoresCotaCerta.esmeralda),
      'atual' => (Icons.radio_button_checked, CoresCotaCerta.esmeralda),
      _ => (Icons.radio_button_unchecked, CoresCotaCerta.textoSecundario),
    };
    final situacao = switch (etapa.situacao) {
      'feita' => 'feita',
      'atual' => 'etapa atual',
      _ => 'a seguir',
    };
    return Semantics(
      // PGX-459: sem data, ela sai do rótulo (o leitor lia "Aberto, , feita").
      label: [etapa.rotulo, quando, situacao].where((p) => p.isNotEmpty).join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icone, size: 20, color: cor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                etapa.rotulo,
                style: TextStyle(fontWeight: etapa.situacao == 'atual' ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
            Text(quando, style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
          ],
        ),
      ),
    );
  }
}

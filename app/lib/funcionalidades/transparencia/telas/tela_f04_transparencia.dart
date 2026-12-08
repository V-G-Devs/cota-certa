import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../dados/transparencia_repositorio.dart';
import '../estado/transparencia_providers.dart';
import 'secao_caixa.dart';
import 'secao_historico.dart';

enum SecaoF04 { topo, caixa, historico }

class TelaF04Transparencia extends ConsumerStatefulWidget {
  const TelaF04Transparencia({
    super.key,
    required this.bolaoId,
    this.secao = SecaoF04.topo,
  });
  final String bolaoId;
  final SecaoF04 secao;

  @override
  ConsumerState<TelaF04Transparencia> createState() =>
      _TelaF04TransparenciaState();
}

class _TelaF04TransparenciaState extends ConsumerState<TelaF04Transparencia> {
  final _caixa = GlobalKey();
  final _historico = GlobalKey();
  bool _rolou = false;
  bool _cobrando = false;

  Future<void> _cobrar() async {
    setState(() => _cobrando = true);
    String mensagem;
    try {
      final cobrado = await ref
          .read(transparenciaRepositorioProvider)
          .cobrarOrganizador(widget.bolaoId);
      mensagem = cobrado
          ? 'Organizador avisado.'
          : 'O organizador já recebeu um aviso recente.';
    } on ErroApp catch (e) {
      mensagem = e.mensagem;
    } finally {
      if (mounted) setState(() => _cobrando = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mensagem)));
    }
  }

  void _rolarAteSecao() {
    if (_rolou || widget.secao == SecaoF04.topo) return;
    _rolou = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final alvo = widget.secao == SecaoF04.caixa
          ? _caixa.currentContext
          : _historico.currentContext;
      if (alvo != null) Scrollable.ensureVisible(alvo);
    });
  }

  @override
  Widget build(BuildContext context) {
    final consulta = transparenciaProvider(widget.bolaoId);
    final resposta = ref.watch(consulta);
    final dados = resposta.value;
    if (dados != null) _rolarAteSecao();
    final atrasados = dados?.alertas['repasses_atrasados'] as int? ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transparência'),
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/inicio'),
        ),
      ),
      body: SafeArea(
        child: dados == null
            ? resposta.hasError
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: FaixaAviso(
                        resposta.error is ErroApp
                            ? (resposta.error! as ErroApp).mensagem
                            : 'Não foi possível abrir a transparência.',
                        tipo: TipoFaixa.erro,
                        acao: TextButton(
                          onPressed: () => ref.invalidate(consulta),
                          child: const Text('Tentar novamente'),
                        ),
                      ),
                    )
                  : const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        if (dados.alertas['registro_nao_declarado'] == true)
                          const FaixaAviso(
                            'Registro não declarado',
                            tipo: TipoFaixa.erro,
                          ),
                        if (dados.alertas['rateio_atrasado'] == true)
                          const FaixaAviso(
                            'Rateio atrasado',
                            tipo: TipoFaixa.alerta,
                          ),
                        if (atrasados > 0)
                          FaixaAviso(
                            atrasados == 1
                                ? '1 repasse atrasado'
                                : '$atrasados repasses atrasados',
                            tipo: TipoFaixa.alerta,
                          ),
                        if (dados.alertas['cancelado_motivo']
                            case final String motivo)
                          FaixaAviso(switch (motivo) {
                            'conta_excluida' =>
                              'Bolão cancelado após exclusão da conta.',
                            'rascunho_expirado' => 'O rascunho expirou.',
                            _ => 'Bolão cancelado pelo organizador.',
                          }, tipo: TipoFaixa.alerta),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () =>
                                  context.go('/bolao/${widget.bolaoId}/caixa'),
                              child: const Text('Ver caixa'),
                            ),
                            OutlinedButton(
                              onPressed: () => context.go(
                                '/bolao/${widget.bolaoId}/historico',
                              ),
                              child: const Text('Ver histórico'),
                            ),
                          ],
                        ),
                        Text(
                          'Linha do tempo',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        for (final marco in dados.linhaDoTempo) _Marco(marco),
                        Text(
                          'Fotos dos bilhetes',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const Text(
                          'Código do bilhete borrado para participantes. Cada foto tem hash e horário do servidor.',
                        ),
                        if (dados.fotos.isEmpty)
                          const Text('Nenhuma foto publicada.'),
                        for (final foto in dados.fotos)
                          _Foto(foto, key: ValueKey(foto.localizacao)),
                        if (dados.podeCobrarFotos)
                          OutlinedButton(
                            onPressed: _cobrando ? null : _cobrar,
                            child: const Text('Cobrar o organizador'),
                          ),
                        const Divider(),
                        SecaoCaixa(dados.caixa, key: _caixa),
                        const Divider(),
                        SecaoHistorico(widget.bolaoId, key: _historico),
                        TextButton(
                          onPressed: () =>
                              context.push('/bolao/${widget.bolaoId}/denuncia'),
                          child: const Text('Algo não bate? Avisar'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Marco extends StatelessWidget {
  const _Marco(this.marco);
  final Map<String, dynamic> marco;

  @override
  Widget build(BuildContext context) {
    final instante = DateTime.tryParse(
      (marco['em'] ?? marco['previsto_em']) as String? ?? '',
    );
    final horario = instante == null ? '' : formatarDataHora(instante);
    final dados = marco['dados'] as Map<String, dynamic>? ?? const {};
    final (titulo, resumo) = switch (marco['marco']) {
      'compromisso_semente' => (
        'Compromisso da semente',
        dados['compromisso_hex'] as String?,
      ),
      'fechamento' when marco['em'] == null => (
        'Aguardando fechamento em $horario',
        null,
      ),
      'fechamento' => ('Fechamento', null),
      'fim_conciliacao' => (
        'Fim da confirmação dos pagamentos',
        '${(dados['cotas_entraram'] as num? ?? 0) == 1 ? '1 cota entrou' : '${dados['cotas_entraram']} cotas entraram'} e '
            '${(dados['cotas_ficaram_de_fora'] as num? ?? 0) == 1 ? '1 ficou' : '${dados['cotas_ficaram_de_fora']} ficaram'} de fora.',
      ),
      'lista_selada' => (
        'Jogos selados',
        '${dados['codigo_publico']} · ${dados['origem'] == 'manual' ? 'Manual' : 'Automático'}',
      ),
      'registro' => (
        'Registro na lotérica',
        '${plural((dados['registrados'] as num? ?? 0).toInt(), 'registrado', 'registrados')} e '
            '${plural((dados['nao_registrados'] as num? ?? 0).toInt(), 'não registrado', 'não registrados')}.'
            '\nDevolução devida ${formatarCentavos(dados['devolucao_devida_ct'] as int? ?? 0)}'
            ' · registrada ${formatarCentavos(dados['devolucao_registrada_ct'] as int? ?? 0)}',
      ),
      'fotos' => ('Fotos publicadas', '${dados['no_prazo']} no prazo.'),
      'sorteio' => (
        'Sorteio',
        dados['estado_resultado'] == 'oficial'
            ? 'Resultado oficial'
            : 'Resultado provisório',
      ),
      'rateio' => (
        'Rateio confirmado',
        'Prêmio recebido ${formatarCentavos(dados['recebido_ct'] as int? ?? 0)}',
      ),
      _ => ('Atualização do bolão', null),
    };
    return ListTile(
      leading: const Icon(Icons.schedule),
      title: Text(titulo),
      subtitle: Text([if (marco['em'] != null) horario, ?resumo].join('\n')),
    );
  }
}

class _Foto extends ConsumerWidget {
  const _Foto(this.foto, {super.key});
  final FotoTransparencia foto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consulta = fotoTransparenciaProvider(foto.localizacao);
    final url = ref.watch(consulta);
    Widget recarregar() => TextButton(
      onPressed: () => ref.invalidate(consulta),
      child: const Text('Recarregar foto'),
    );

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (foto.classificacao != 'no_prazo')
            const FaixaAviso('Foto atrasada', tipo: TipoFaixa.erro),
          ListTile(
            title: Text(formatarDataHora(foto.recebidoEm)),
            subtitle: Text(switch (foto.origem) {
              'camera' => 'Câmera',
              'galeria' => 'Galeria',
              _ => 'Origem não informada',
            }),
          ),
          url.when(
            data: (endereco) => InkWell(
              onTap: () => _abrirFoto(context, endereco),
              child: Image.network(
                endereco,
                height: 152,
                fit: BoxFit.contain,
                semanticLabel: 'Abrir foto do bilhete',
                errorBuilder: (_, _, _) => recarregar(),
              ),
            ),
            error: (_, _) => recarregar(),
            loading: () => const Center(child: CircularProgressIndicator()),
          ),
        ],
      ),
    );
  }

  void _abrirFoto(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Foto do bilhete'),
            leading: const CloseButton(),
          ),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Expanded(
                  child: Center(
                    child: InteractiveViewer(
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const Text('Foto indisponível.'),
                      ),
                    ),
                  ),
                ),
                Text('Recebida em ${formatarDataHora(foto.recebidoEm)}'),
                Text(foto.carimbada ? 'Carimbada' : 'Carimbo pendente'),
                SelectableText('Hash do original\n${foto.hash}'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../auth/estado/sessao.dart';
import '../../inicio/estado/meus_boloes.dart';
import '../dados/modelos.dart';
import '../estado/minha_conta.dart';

const _rota = '/privacidade/excluir-conta';
final _rotaCodificada = Uri.encodeComponent(_rota);

/// Impedimentos e pedido ativo da pessoa logada (`null` sem sessão).
final impedimentosExclusaoProvider = FutureProvider.autoDispose<ImpedimentosExclusao?>((ref) async {
  if (ref.watch(sessaoProvider.select((s) => s?.user.id)) == null) return null;
  return ref.watch(contaRepositorioProvider).consultarImpedimentos();
}, retry: (_, _) => null);

/// PGX-441: ação que pediu reautenticação ('pedir' ou 'reemitir'). Fica só na memória: um
/// link direto para a tela nunca dispara o pedido sozinho; só a volta da reautenticação.
typedef ExclusaoPendente = ({String acao, int reautenticacoes});

class AcaoExclusaoPendente extends Notifier<ExclusaoPendente?> {
  @override
  ExclusaoPendente? build() => null;

  void marcar(String acao, int reautenticacoes) => state = (acao: acao, reautenticacoes: reautenticacoes);

  ExclusaoPendente? consumir() {
    final p = state;
    state = null;
    return p;
  }
}

final acaoExclusaoPendenteProvider =
    NotifierProvider<AcaoExclusaoPendente, ExclusaoPendente?>(AcaoExclusaoPendente.new);

String rotuloEstadoPedido(String estado) => switch (estado) {
      'solicitado' => 'Solicitado',
      'agendado' => 'Agendado',
      'concluido' => 'Concluído',
      _ => estado,
    };

String _motivo(String motivo) => switch (motivo) {
      'organiza_bolao_em_andamento' => 'Você organiza este bolão em andamento',
      'participa_bolao_em_andamento' => 'Você participa deste bolão em andamento',
      _ => 'Bolão em andamento',
    };

/// X04 Excluir conta (`/privacidade/excluir-conta`, pública).
class ExcluirContaTela extends ConsumerStatefulWidget {
  const ExcluirContaTela({super.key});
  @override
  ConsumerState<ExcluirContaTela> createState() => _ExcluirContaTelaState();
}

class _ExcluirContaTelaState extends ConsumerState<ExcluirContaTela> {
  /// Uma chave por abertura da tela: duplo toque e novas tentativas caem no mesmo pedido.
  final _chave = const Uuid().v4();
  final _confirmacao = TextEditingController();
  bool _enviando = false;
  String? _erro;
  PedidoExclusao? _feito;

  @override
  void initState() {
    super.initState();
    // PGX-441: de volta da reautenticação, o pedido segue sem digitar de novo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _retomar();
    });
    // A CodigoTela volta com go para esta mesma rota e a página é reaproveitada (sem novo
    // initState): segue assim que a reautenticação é registrada.
    ref.listenManual(reautenticacoesProvider, (_, _) => _retomar());
  }

  /// Segue com a ação pendente só se a reautenticação deu certo depois que ela foi marcada.
  void _retomar() {
    final p = ref.read(acaoExclusaoPendenteProvider.notifier).consumir();
    if (p == null || ref.read(sessaoProvider) == null) return;
    if (ref.read(reautenticacoesProvider) <= p.reautenticacoes) return;
    switch (p.acao) {
      case 'pedir':
        _confirmacao.text = 'EXCLUIR';
        _pedir();
      case 'reemitir':
        _reemitir();
    }
  }

  @override
  void dispose() {
    _confirmacao.dispose();
    super.dispose();
  }

  Future<void> _pedir() =>
      _executar('pedir', () => ref.read(contaRepositorioProvider).solicitarExclusao(chave: _chave));

  /// Recibo perdido (resposta sem recibo ou pedido de outra aba): troca por um novo.
  Future<void> _reemitir() => _executar('reemitir', () => ref.read(contaRepositorioProvider).reemitirRecibo());

  Future<void> _executar(String acao, Future<PedidoExclusao> Function() chamada) async {
    if (_enviando) return;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final r = await chamada();
      ref.invalidate(minhaContaProvider);
      if (mounted) setState(() => _feito = r);
    } on ErroApp catch (e) {
      if (!mounted) return;
      if (e.codigo == 'reautenticacao_necessaria') {
        // PGX-441: push, para o Voltar (e o voltar do Android) trazer de volta esta tela.
        ref.read(acaoExclusaoPendenteProvider.notifier).marcar(acao, ref.read(reautenticacoesProvider));
        setState(() => _enviando = false);
        await context.push('/entrar?reautenticar=1&redirectTo=$_rotaCodificada');
        // voltou sem reautenticar: descarta a pendência
        if (mounted) _retomar();
        return;
      }
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _sair() async {
    try {
      await ref.read(autenticacaoRepositorioProvider).sair();
    } catch (_) {
      // sem rede: sai neste aparelho do mesmo jeito (como na X01)
    }
    ref.read(sessaoProvider.notifier).definir(null);
    ref.invalidate(minhaContaProvider);
    ref.invalidate(meusBoloesProvider);
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final logado = ref.watch(sessaoProvider) != null;
    return Scaffold(
      backgroundColor: CoresCotaCerta.nuvem,
      appBar: AppBar(
        title: const Text('Excluir conta'),
        backgroundColor: CoresCotaCerta.nuvem,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go(logado ? '/perfil' : '/'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Explicacao(),
              const SizedBox(height: 16),
              if (!logado)
                FilledButton(
                  onPressed: () => context.go('/entrar?redirectTo=$_rotaCodificada'),
                  child: const Text('Entrar para pedir a exclusão'),
                )
              else
                _areaLogada(),
              const SizedBox(height: 28),
              const _ConsultaPedido(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _areaLogada() {
    final feito = _feito;
    if (feito != null) {
      return _Recibo(pedido: feito, aoSair: _sair, aoReemitir: _enviando ? null : _reemitir, erro: _erro);
    }
    return switch (ref.watch(impedimentosExclusaoProvider)) {
      AsyncData(value: final ImpedimentosExclusao? dados) when dados != null => _formulario(dados),
      AsyncError() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FaixaAviso('Não foi possível carregar seus bolões.', tipo: TipoFaixa.erro),
            TextButton(
              onPressed: () => ref.invalidate(impedimentosExclusaoProvider),
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      _ => const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
    };
  }

  Widget _formulario(ImpedimentosExclusao dados) {
    final ativo = dados.pedidoAtivo;
    if (ativo != null) {
      return _Cartao(
        children: [
          const Text('Você já pediu a exclusão', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          _ResumoPedido(pedido: ativo),
          const SizedBox(height: 8),
          const Text(
            'Perdeu o recibo? Gere um novo. O anterior deixa de valer.',
            style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
          ),
          if (_erro != null) ...[const SizedBox(height: 8), FaixaAviso(_erro!, tipo: TipoFaixa.erro)],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _enviando ? null : _reemitir, child: const Text('Gerar novo recibo')),
          ),
        ],
      );
    }
    final pronto = _confirmacao.text.trim() == 'EXCLUIR';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dados.impedimentos.isNotEmpty) ...[
          _Cartao(
            children: [
              const Text('Bolões em andamento', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              for (final i in dados.impedimentos)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(i.bolaoNome, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(_motivo(i.motivo), style: const TextStyle(fontSize: 13)),
                      if (i.liberacaoPrevista case final l?)
                        Text(
                          'Liberação prevista em ${formatarData(l)}',
                          style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                'Seu pedido nunca é recusado. O que depende destes bolões será apagado quando eles terminarem.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          key: const Key('campo-confirmacao'),
          controller: _confirmacao,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Digite EXCLUIR', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        if (_erro != null) ...[const SizedBox(height: 8), FaixaAviso(_erro!, tipo: TipoFaixa.erro)],
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: CoresCotaCerta.vermelho),
          onPressed: pronto && !_enviando ? _pedir : null,
          child: const Text('Pedir exclusão'),
        ),
      ],
    );
  }
}

class _Explicacao extends StatelessWidget {
  const _Explicacao();
  @override
  Widget build(BuildContext context) => const _Cartao(
        children: [
          Text('O que acontece', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          SizedBox(height: 8),
          Text('Apagamos seu nome, seu telefone e suas sessões em até 30 dias.'),
          SizedBox(height: 6),
          Text(
            'Ficam guardados o histórico dos bolões e os aceites dos documentos, com seu nome trocado '
            'por "Participante removido".',
          ),
          SizedBox(height: 6),
          Text(
            'Dados que o organizador copiou fora do app, como WhatsApp ou extrato do banco, não são '
            'alcançados por este pedido.',
            style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
          ),
        ],
      );
}

class _Recibo extends StatelessWidget {
  const _Recibo({required this.pedido, required this.aoSair, required this.aoReemitir, this.erro});
  final PedidoExclusao pedido;
  final Future<void> Function() aoSair;
  final VoidCallback? aoReemitir;
  final String? erro;

  @override
  Widget build(BuildContext context) {
    final recibo = pedido.recibo;
    return _Cartao(
      children: [
        const Text('Pedido registrado', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 10),
        const Text('Protocolo', style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
        SelectableText(pedido.protocolo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        if (recibo != null) ...[
          const SizedBox(height: 8),
          const Text('Recibo', style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
          SelectableText(recibo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: 'Protocolo: ${pedido.protocolo}\nRecibo: $recibo'));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Protocolo e recibo copiados.')));
                }
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copiar'),
            ),
          ),
          const FaixaAviso(
            'Guarde este recibo. Ele é a única forma de consultar o pedido depois que a conta for apagada.',
            tipo: TipoFaixa.alerta,
          ),
        ] else ...[
          const SizedBox(height: 8),
          const FaixaAviso(
            'Este aparelho não recebeu o recibo deste pedido. Gere um novo; o anterior deixa de valer.',
            tipo: TipoFaixa.alerta,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: aoReemitir, child: const Text('Gerar novo recibo')),
          ),
        ],
        if (erro case final e?) ...[const SizedBox(height: 8), FaixaAviso(e, tipo: TipoFaixa.erro)],
        const SizedBox(height: 8),
        _ResumoPedido(
          pedido: PedidoResumo(
            protocolo: pedido.protocolo,
            estado: pedido.estado,
            prazoEm: pedido.prazoEm,
            liberacaoPrevista: pedido.liberacaoPrevista,
          ),
          mostrarProtocolo: false,
        ),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: aoSair, child: const Text('Sair')),
      ],
    );
  }
}

class _ResumoPedido extends StatelessWidget {
  const _ResumoPedido({required this.pedido, this.mostrarProtocolo = true});
  final PedidoResumo pedido;
  final bool mostrarProtocolo;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mostrarProtocolo) SelectableText(pedido.protocolo, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(rotuloEstadoPedido(pedido.estado), style: const TextStyle(fontWeight: FontWeight.w600)),
          if (pedido.prazoEm case final p?) Text('Prazo: até ${formatarData(p)}'),
          if (pedido.liberacaoPrevista case final l?) Text('Liberação prevista em ${formatarData(l)}'),
          if (pedido.concluidoEm case final c?) Text('Concluído em ${formatarData(c)}'),
        ],
      );
}

class _ConsultaPedido extends ConsumerStatefulWidget {
  const _ConsultaPedido();
  @override
  ConsumerState<_ConsultaPedido> createState() => _ConsultaPedidoState();
}

class _ConsultaPedidoState extends ConsumerState<_ConsultaPedido> {
  final _protocolo = TextEditingController();
  final _recibo = TextEditingController();
  bool _consultando = false;
  String? _erro;
  PedidoResumo? _resultado;

  @override
  void dispose() {
    _protocolo.dispose();
    _recibo.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    setState(() {
      _consultando = true;
      _erro = null;
      _resultado = null;
    });
    try {
      final r = await ref.read(contaRepositorioProvider).consultarPedido(
            protocolo: _protocolo.text.trim().toUpperCase(),
            recibo: _recibo.text.trim().toUpperCase(),
          );
      if (mounted) setState(() => _resultado = r);
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pronto = _protocolo.text.trim().isNotEmpty && _recibo.text.trim().isNotEmpty && !_consultando;
    final r = _resultado;
    return _Cartao(
      children: [
        const Text('Consultar pedido', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 10),
        TextField(
          key: const Key('campo-protocolo'),
          controller: _protocolo,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Protocolo', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('campo-recibo'),
          controller: _recibo,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Recibo', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: pronto ? _consultar : null, child: const Text('Consultar')),
        if (_erro != null) ...[const SizedBox(height: 8), FaixaAviso(_erro!, tipo: TipoFaixa.erro)],
        if (r != null) ...[const SizedBox(height: 10), _ResumoPedido(pedido: r)],
      ],
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
        color: CoresCotaCerta.papel,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

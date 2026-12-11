import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/relogio.dart';
import '../../../nucleo/tema.dart';
import '../../auth/estado/sessao.dart';
import '../../avisos/telas/convite_tela_inicial.dart';
import '../../conta/estado/minha_conta.dart';
import '../estado/convite_providers.dart';
import '../estado/reserva_pendente_provider.dart';
import 'combinados_modal.dart';

/// Prazo de reserva da configuração (o servidor decide; aqui é só a prévia do rodapé).
const _prazoReserva = Duration(hours: 48);

/// C03 Reservar. Sem sessão guarda o formulário e passa pelo login; ao voltar, envia uma vez com a
/// mesma chave de idempotência. Com oferta da fila ativa, aceita a oferta em vez de reservar.
class C03ReservarTela extends ConsumerStatefulWidget {
  const C03ReservarTela({super.key, required this.codigo});
  final String codigo;

  @override
  ConsumerState<C03ReservarTela> createState() => _C03ReservarTelaState();
}

class _C03ReservarTelaState extends ConsumerState<C03ReservarTela> {
  late String _chave = chaveIdempotenciaReserva();
  final _nome = TextEditingController();
  final _parceiro = TextEditingController();
  int _quantidade = 1;
  bool _dividida = false;
  bool _dezoito = false;
  bool _aceite = false;
  bool _enviando = false;
  String? _aviso;
  ErroApp? _erro;
  ReservaFeita? _feita;

  @override
  void initState() {
    super.initState();
    final conta = ref.read(minhaContaProvider).value;
    _nome.text = conta?.nome ?? '';
    // Volta do login com o pedido guardado: envia uma vez (a chave é a mesma da primeira tela).
    WidgetsBinding.instance.addPostFrameCallback((_) => _retomarPedido());
    // PGX-488: no primeiro acesso C03 pode montar antes dos termos; o pedido espera o aceite.
    ref.listenManual(minhaContaProvider, (_, _) => _retomarPedido());
  }

  void _retomarPedido() {
    if (!mounted || ref.read(sessaoProvider) == null) return;
    final conta = ref.read(minhaContaProvider).value;
    // Sem a conta ou com aceite pendente o servidor recusa (aceite_pendente) e o pedido se perderia.
    if (conta == null || conta.aceitesPendentes) return;
    final p = ref.read(reservaPendenteProvider.notifier).consumir(widget.codigo);
    if (p == null) return;
    setState(() {
      _chave = p.chave;
      _nome.text = p.nome;
      _quantidade = p.quantidade;
      _dividida = p.divididaCom != null;
      _parceiro.text = p.divididaCom ?? '';
      _dezoito = p.declarou18;
      _aceite = true;
    });
    _enviar(p);
  }

  @override
  void dispose() {
    _nome.dispose();
    _parceiro.dispose();
    super.dispose();
  }

  Future<void> _enviar(PedidoReserva p) async {
    setState(() {
      _enviando = true;
      _erro = null;
      _aviso = null;
    });
    final repo = ref.read(conviteRepositorioProvider);
    try {
      final r = p.filaId != null
          ? await repo.aceitarOferta(p)
          : await repo.reservar(p);
      if (!mounted) return;
      setState(() => _feita = r);
      ref.invalidate(conviteProvider(widget.codigo));
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erro = e);
      if (e.codigo == 'combinados_desatualizados') {
        setState(() => _aceite = false);
        ref.invalidate(conviteProvider(widget.codigo));
        final novo = await ref.read(conviteProvider(widget.codigo).future);
        if (mounted && novo.combinados != null) await mostrarCombinados(context, novo.combinados!);
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _tocarReservar(ResumoConvite r) {
    setState(() {
      _aviso = null;
      _erro = null;
    });
    if (!_dezoito || !_aceite) {
      setState(() => _aviso = mensagemDoCodigo('combinados_nao_aceitos'));
      return;
    }
    final nome = _nome.text.trim();
    if (nome.length < 2) {
      setState(() => _aviso = mensagemDoCodigo('nome_obrigatorio'));
      return;
    }
    final parceiro = _parceiro.text.trim();
    final oferta = r.minhaSituacao?.fila;
    final p = PedidoReserva(
      codigo: widget.codigo,
      quantidade: _quantidade,
      nome: nome,
      divididaCom: _dividida && parceiro.isNotEmpty ? parceiro : null,
      declarou18: _dezoito,
      versaoCombinados: r.combinados?.versao ?? 1,
      chave: _chave,
      filaId: oferta != null && oferta.ofertada ? oferta.id : null,
    );
    if (ref.read(sessaoProvider) == null) {
      ref.read(reservaPendenteProvider.notifier).guardar(p);
      context.go('/entrar?redirectTo=${Uri.encodeComponent('/b/${widget.codigo}/reservar')}');
      return;
    }
    _enviar(p);
  }

  @override
  Widget build(BuildContext context) {
    final convite = ref.watch(conviteProvider(widget.codigo));
    final r = convite.value;
    Widget corpo;
    if (_feita != null) {
      corpo = _Sucesso(reserva: _feita!);
    } else if (r == null) {
      corpo = convite.hasError
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: FaixaAviso(
                'Sem internet para carregar este convite',
                tipo: TipoFaixa.erro,
                acao: TextButton(
                  onPressed: () => ref.invalidate(conviteProvider(widget.codigo)),
                  child: const Text('Tentar novamente'),
                ),
              ),
            )
          : const Center(child: CircularProgressIndicator());
    } else if (r.situacao != SituacaoConvite.ok || !(r.bolao?.aberto ?? false)) {
      corpo = Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FaixaAviso(
              r.situacao == SituacaoConvite.revogado
                  ? mensagemDoCodigo('convite_revogado')
                  : r.situacao == SituacaoConvite.inexistente
                  ? mensagemDoCodigo('convite_inexistente')
                  : mensagemDoCodigo('bolao_nao_aberto'),
              tipo: TipoFaixa.alerta,
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => context.go('/b/${widget.codigo}'), child: const Text('Ver o convite')),
          ],
        ),
      );
    } else {
      corpo = _formulario(r);
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/b/${widget.codigo}'),
        ),
        title: const Text('Reservar cotas', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(child: corpo),
    );
  }

  Widget _formulario(ResumoConvite r) {
    final b = r.bolao!;
    final c = r.contagens!;
    final minha = r.minhaSituacao;
    final oferta = minha?.fila != null && minha!.fila!.ofertada ? minha.fila : null;
    final maximo = oferta != null
        ? oferta.quantidade
        : math.min(b.maxPorPessoa - (minha?.cotas ?? 0), c.disponiveis);
    final q = _quantidade.clamp(1, math.max(1, maximo)).toInt();
    if (q != _quantidade) _quantidade = q;
    final agora = ref.watch(agoraProvider)();
    final vale = b.fechaEm != null && b.fechaEm!.isBefore(agora.add(_prazoReserva)) ? b.fechaEm! : agora.add(_prazoReserva);
    final conta = ref.watch(minhaContaProvider).value;
    final logado = ref.watch(sessaoProvider) != null;
    final erro = _erro;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TituloTela(b.nome),
          const SizedBox(height: 4),
          Text('${formatarCentavos(b.cotaCt)} por cota', style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
          if (oferta != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(
              'Vaga da lista de espera: até ${oferta.quantidade} cota(s)'
              '${oferta.ofertaAte == null ? '' : ', reserve até ${formatarDataHora(oferta.ofertaAte!)}'}.',
              tipo: TipoFaixa.alerta,
            ),
          ],
          const SizedBox(height: 16),
          if (maximo < 1)
            FaixaAviso(
              (minha?.cotas ?? 0) >= b.maxPorPessoa ? mensagemDoCodigo('limite_por_pessoa') : mensagemDoCodigo('cotas_esgotadas'),
              tipo: TipoFaixa.alerta,
            )
          else ...[
            Row(
              children: [
                const Expanded(child: Text('Quantas cotas?', style: TextStyle(fontWeight: FontWeight.w700))),
                IconButton(
                  key: const Key('c03-menos'),
                  tooltip: 'Menos uma cota',
                  onPressed: _quantidade > 1 ? () => setState(() => _quantidade--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Semantics(
                  label: '$_quantidade cotas',
                  excludeSemantics: true,
                  child: Text('$_quantidade', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  key: const Key('c03-mais'),
                  tooltip: 'Mais uma cota',
                  onPressed: _quantidade < maximo ? () => setState(() => _quantidade++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            Text('Total: ${formatarCentavos(b.cotaCt * _quantidade)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const Key('c03-nome'),
            controller: _nome,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Seu nome', helperText: 'Os outros veem só o primeiro nome e a inicial.'),
          ),
          if (logado && conta != null) ...[
            const SizedBox(height: 8),
            Text('Celular: ${conta.telefoneE164}', style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
          ],
          const SizedBox(height: 8),
          CheckboxListTile(
            // PGX-427: caixa à esquerda, como em 'Li e aceito os combinados'.
            controlAffinity: ListTileControlAffinity.leading,
            key: const Key('c03-dividida'),
            contentPadding: EdgeInsets.zero,
            value: _dividida,
            onChanged: (v) => setState(() => _dividida = v ?? false),
            title: const Text('Esta cota é dividida com outra pessoa'),
          ),
          if (_dividida) ...[
            TextField(
              key: const Key('c03-parceiro'),
              controller: _parceiro,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nome de quem divide com você'),
            ),
            const SizedBox(height: 4),
            const Text('O prêmio vai para o titular.', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
          ],
          CheckboxListTile(
            // PGX-427: caixa à esquerda, como em 'Li e aceito os combinados'.
            controlAffinity: ListTileControlAffinity.leading,
            key: const Key('c03-18'),
            contentPadding: EdgeInsets.zero,
            value: _dezoito,
            onChanged: (v) => setState(() => _dezoito = v ?? false),
            title: const Text('Tenho 18 anos ou mais'),
          ),
          Row(
            children: [
              Checkbox(key: const Key('c03-aceite'), value: _aceite, onChanged: (v) => setState(() => _aceite = v ?? false)),
              const Expanded(child: Text('Li e aceito os combinados do bolão')),
              if (r.combinados != null)
                TextButton(
                  key: const Key('c03-ler-combinados'),
                  onPressed: () => mostrarCombinados(context, r.combinados!),
                  child: const Text('ler'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: CoresCotaCerta.linha),
              borderRadius: BorderRadius.circular(16),
              color: CoresCotaCerta.papel,
            ),
            child: const Text('Cota · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          Text(
            'Sua reserva vale até ${formatarDataHora(vale)}. Pague o Pix direto ao organizador antes disso.',
            style: const TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          if (_aviso != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(_aviso!, tipo: TipoFaixa.erro),
          ],
          if (erro != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(
              erro.codigo == 'limite_por_pessoa' && erro.detalhe != null
                  ? 'Você ainda pode reservar ${erro.detalhe} cota(s).'
                  : erro.mensagem,
              tipo: TipoFaixa.erro,
              acao: erro.codigo == 'cotas_esgotadas'
                  ? TextButton(onPressed: () => context.go('/b/${widget.codigo}'), child: const Text('Entrar na lista de espera'))
                  : null,
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('c03-reservar'),
            onPressed: _enviando || maximo < 1 ? null : () => _tocarReservar(r),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: _enviando
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Reservar e ver o Pix'),
          ),
        ],
      ),
    );
  }
}

class _Sucesso extends StatelessWidget {
  const _Sucesso({required this.reserva});
  final ReservaFeita reserva;

  @override
  Widget build(BuildContext context) {
    final n = reserva.numeros;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TituloTela('Cotas reservadas'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: CoresCotaCerta.tinta, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.length == 1 ? 'Cota ${n.single}' : 'Cotas ${n.join(', ')}',
                  style: const TextStyle(fontFamily: 'ClashDisplay', fontSize: 26, color: CoresCotaCerta.nuvem),
                ),
                const SizedBox(height: 4),
                // PGX-433: concorda com o número de cotas.
                Text(
                  '${n.length == 1 ? 'reservada' : 'reservadas'} — NÃO VÁLIDO ATÉ O PAGAMENTO',
                  style: const TextStyle(color: CoresCotaCerta.ouro, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Total ${formatarCentavos(reserva.totalCt)} · pague até ${formatarDataHora(reserva.expiraEm)}',
                  style: const TextStyle(color: Color(0xFFA9BDB5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const ConviteTelaInicial(),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('c03-ver-pix'),
            onPressed: () => context.go('/bolao/${reserva.bolaoId}/pix/${reserva.reservaId}'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: const Text('Ver o Pix'),
          ),
          const SizedBox(height: 8),
          const Text(
            'O pagamento é direto ao organizador. O Cota Certa não recebe dinheiro.',
            textAlign: TextAlign.center,
            style: TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
        ],
      ),
    );
  }
}

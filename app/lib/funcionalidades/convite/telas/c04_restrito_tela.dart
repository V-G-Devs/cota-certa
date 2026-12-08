import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../../auth/estado/sessao.dart';
import '../../conta/estado/minha_conta.dart';
import '../estado/convite_providers.dart';
import '../estado/reserva_pendente_provider.dart';
import 'combinados_modal.dart';

/// Já pode reservar num bolão com aprovação. Quem decide é o servidor (`entrada_liberada`); ter cota
/// agora também basta.
bool entradaLiberada(MinhaSituacao? m) => m != null && (m.entradaLiberada || m.cotas > 0);

/// C02 dá lugar a C04 quando o bolão pede aprovação (e a pessoa ainda não foi aprovada) ou está lotado.
bool mostrarC04(ResumoConvite r) {
  final b = r.bolao;
  if (b == null || !b.aberto) return false;
  if (b.exigeAprovacao && !entradaLiberada(r.minhaSituacao)) return true;
  return r.lotado;
}

/// C04: "Bolão lotado" (lista de espera) ou "Pede aprovação" (pedido ao organizador). Mesmo
/// formulário de C03, sem o bilhete; sem sessão passa pelo login e envia ao voltar.
class C04RestritoTela extends ConsumerStatefulWidget {
  const C04RestritoTela({super.key, required this.codigo, required this.resumo});
  final String codigo;
  final ResumoConvite resumo;

  @override
  ConsumerState<C04RestritoTela> createState() => _C04RestritoTelaState();
}

class _C04RestritoTelaState extends ConsumerState<C04RestritoTela> {
  final _nome = TextEditingController();
  int _quantidade = 1;
  bool _dezoito = false;
  bool _aceite = false;
  bool _enviando = false;
  String? _aviso;
  EntradaFila? _feita;

  bool get _aprovacao => widget.resumo.bolao!.exigeAprovacao && !entradaLiberada(widget.resumo.minhaSituacao);

  @override
  void initState() {
    super.initState();
    _nome.text = ref.read(minhaContaProvider).value?.nome ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(sessaoProvider) == null) return;
      final p = ref.read(filaPendenteProvider.notifier).consumir(widget.codigo);
      if (p != null) _enviar(p);
    });
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _enviar(PedidoFila p) async {
    setState(() {
      _enviando = true;
      _aviso = null;
    });
    try {
      final r = await ref.read(conviteRepositorioProvider).entrarFila(p);
      if (!mounted) return;
      setState(() => _feita = r);
      ref.invalidate(conviteProvider(widget.codigo));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _tocar() {
    setState(() => _aviso = null);
    if (!_dezoito || !_aceite) {
      setState(() => _aviso = mensagemDoCodigo('combinados_nao_aceitos'));
      return;
    }
    final nome = _nome.text.trim();
    if (nome.length < 2) {
      setState(() => _aviso = mensagemDoCodigo('nome_obrigatorio'));
      return;
    }
    final p = PedidoFila(
      codigo: widget.codigo,
      quantidade: _quantidade,
      nome: nome,
      declarou18: _dezoito,
      versaoCombinados: widget.resumo.combinados?.versao ?? 1,
    );
    if (ref.read(sessaoProvider) == null) {
      ref.read(filaPendenteProvider.notifier).guardar(p);
      context.go('/entrar?redirectTo=${Uri.encodeComponent('/b/${widget.codigo}')}');
      return;
    }
    _enviar(p);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.resumo;
    final b = r.bolao!;
    final org = b.organizador?.nomeCurto ?? 'organizador';
    final fila = r.minhaSituacao?.fila;
    // PGX-467: o servidor pede a aprovação antes da fila, mas a pessoa precisa saber que lotou.
    final titulo = _aprovacao && !r.lotado ? 'Pede aprovação' : 'Bolão lotado (${b.totalCotas} de ${b.totalCotas})';

    Widget conteudo;
    if (_feita != null) {
      conteudo = FaixaAviso(
        _feita!.motivo == 'aprovacao'
            ? 'Pedido enviado ao $org'
            : 'Você é o ${_feita!.posicao ?? 1}º da fila — avisaremos se liberar vaga',
      );
    } else if (_aprovacao && fila?.motivo == 'aprovacao' && fila?.estado == 'recusada') {
      conteudo = FaixaAviso(mensagemDoCodigo('pedido_recusado'), tipo: TipoFaixa.alerta);
    } else if (_aprovacao && fila?.motivo == 'aprovacao' && fila?.estado == 'aguardando') {
      conteudo = FaixaAviso('Pedido enviado ao $org');
    } else if (!_aprovacao && fila?.motivo == 'lotacao' && fila!.ofertada) {
      conteudo = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FaixaAviso('Abriu vaga para você: até ${fila.quantidade} cota(s).', tipo: TipoFaixa.alerta),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.go('/b/${widget.codigo}/reservar'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: const Text('Reservar agora'),
          ),
        ],
      );
    } else if (!_aprovacao && fila?.motivo == 'lotacao' && fila?.estado == 'aguardando') {
      conteudo = FaixaAviso('Você é o ${fila!.posicao ?? 1}º da fila — avisaremos se liberar vaga');
    } else {
      conteudo = _formulario(r);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TituloTela(b.nome),
          const SizedBox(height: 12),
          Semantics(header: true, child: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20))),
          const SizedBox(height: 6),
          Text(
            switch ((_aprovacao, r.lotado)) {
              (true, true) =>
                'Todas as cotas estão reservadas e este bolão pede aprovação. Peça para participar: '
                    'se o organizador aprovar, você entra na fila de espera.',
              (true, false) => 'Este bolão pede que o organizador aprove cada participante.',
              _ => 'Todas as cotas estão reservadas. Se alguma liberar, a vaga vai para a fila por ordem de chegada.',
            },
            style: const TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 16),
          conteudo,
        ],
      ),
    );
  }

  Widget _formulario(ResumoConvite r) {
    final b = r.bolao!;
    final maximo = math.max(1, b.maxPorPessoa - (r.minhaSituacao?.cotas ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Quantas cotas você quer?', style: TextStyle(fontWeight: FontWeight.w700))),
            IconButton(
              tooltip: 'Menos uma cota',
              onPressed: _quantidade > 1 ? () => setState(() => _quantidade--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$_quantidade', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            IconButton(
              tooltip: 'Mais uma cota',
              onPressed: _quantidade < maximo ? () => setState(() => _quantidade++) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        TextField(
          key: const Key('c04-nome'),
          controller: _nome,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Seu nome'),
        ),
        CheckboxListTile(
          // PGX-427: caixa à esquerda, como em 'Li e aceito os combinados'.
          controlAffinity: ListTileControlAffinity.leading,
          key: const Key('c04-18'),
          contentPadding: EdgeInsets.zero,
          value: _dezoito,
          onChanged: (v) => setState(() => _dezoito = v ?? false),
          title: const Text('Tenho 18 anos ou mais'),
        ),
        Row(
          children: [
            Checkbox(key: const Key('c04-aceite'), value: _aceite, onChanged: (v) => setState(() => _aceite = v ?? false)),
            const Expanded(child: Text('Li e aceito os combinados do bolão')),
            if (r.combinados != null)
              TextButton(onPressed: () => mostrarCombinados(context, r.combinados!), child: const Text('ler')),
          ],
        ),
        if (_aprovacao)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('O organizador vai ver só seu nome e celular para aprovar.', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
          ),
        if (_aviso != null) ...[
          FaixaAviso(_aviso!, tipo: TipoFaixa.erro),
          const SizedBox(height: 8),
        ],
        FilledButton(
          onPressed: _enviando ? null : _tocar,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(_aprovacao ? 'Pedir para participar' : 'Entrar na lista de espera'),
        ),
      ],
    );
  }
}

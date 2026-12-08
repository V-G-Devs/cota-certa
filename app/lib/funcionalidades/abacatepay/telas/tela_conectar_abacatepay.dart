import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../criar_bolao/telas/estrutura_passo.dart' show RotuloSecao;
import '../dados/abacatepay_repositorio.dart';
import '../estado/abacatepay_providers.dart';

/// Valor do Pix de teste da conexão: o mínimo da API v2 do AbacatePay (a D-14.1 previa R$ 0,01).
const valorPixTesteCt = 100;

/// B04 (F16.10, beta): conectar a conta AbacatePay do organizador. A chave vai para a Edge e
/// nunca volta; a declaração de "sem saque" é do organizador (a API não deixa conferir).
class TelaConectarAbacatePay extends ConsumerStatefulWidget {
  const TelaConectarAbacatePay({super.key});

  @override
  ConsumerState<TelaConectarAbacatePay> createState() => _TelaConectarAbacatePayState();
}

class _TelaConectarAbacatePayState extends ConsumerState<TelaConectarAbacatePay> {
  static const _intervalo = Duration(seconds: 5);
  static const _limite = Duration(minutes: 10);

  final _chave = TextEditingController();
  bool _declarou = false;
  String _taxa = 'organizador';
  bool _enviando = false;
  String? _erro;
  PixTesteConexao? _pix;
  Timer? _timer;
  DateTime? _inicioTeste;

  @override
  void dispose() {
    _timer?.cancel();
    _chave.dispose();
    super.dispose();
  }

  AbacatePayRepositorio get _repo => ref.read(abacatepayRepositorioProvider);

  void _acompanhar() {
    if (_timer != null) return;
    _inicioTeste = DateTime.now();
    _timer = Timer.periodic(_intervalo, (_) => _verificar());
  }

  Future<void> _verificar() async {
    if (DateTime.now().difference(_inicioTeste!) > _limite) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    try {
      if (await _repo.verificar() == 'ativa') {
        _timer?.cancel();
        _timer = null;
        ref.invalidate(minhaConexaoProvider);
      }
    } on ErroApp {
      // Tenta de novo no próximo intervalo.
    }
  }

  Future<void> _conectar() async {
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final pix = await _repo.conectar(chave: _chave.text.trim(), taxaPolitica: _taxa);
      _chave.clear();
      if (!mounted) return;
      setState(() => _pix = pix);
      ref.invalidate(minhaConexaoProvider);
      _acompanhar();
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _desconectar() async {
    setState(() => _enviando = true);
    try {
      await _repo.desconectar();
      ref.invalidate(minhaConexaoProvider);
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final beta = ref.watch(abacatepayBetaProvider);
    if (beta case AsyncData(value: false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/inicio');
      });
    }
    final conexao = ref.watch(minhaConexaoProvider);
    return Scaffold(
      backgroundColor: CoresCotaCerta.nuvem,
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        // PGX-446: com fonte grande o título encolhe e o selo Beta continua inteiro.
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(mainAxisSize: MainAxisSize.min, children: [Text('AbacatePay'), SizedBox(width: 8), _SeloBeta()]),
        ),
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/inicio'),
        ),
      ),
      body: SafeArea(
        child: switch ((beta, conexao)) {
          (AsyncData(value: true), AsyncData(:final value)) => _conteudo(value),
          // PGX-443: sem rede, erro com "Tentar de novo" em vez de carregar para sempre.
          (AsyncError(:final error), _) || (_, AsyncError(:final error)) => _erroAoCarregar(error),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _erroAoCarregar(Object erro) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FaixaAviso(
              erro is ErroApp ? erro.mensagem : mensagemDoCodigo('erro_inesperado'),
              tipo: TipoFaixa.erro,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                ref.invalidate(abacatepayBetaProvider);
                ref.invalidate(minhaConexaoProvider);
              },
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      );

  Widget _conteudo(ConexaoAbacatePay? c) {
    final testando = _pix != null || (c?.testando ?? false);
    if (testando && !(c?.ativa ?? false)) _acompanhar();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const FaixaAviso(
          'Com o AbacatePay, o Pix cai na sua conta AbacatePay e o pagamento é confirmado sozinho. '
          'O Cota Certa não toca no dinheiro.',
        ),
        const SizedBox(height: 12),
        if (_erro != null) ...[FaixaAviso(_erro!, tipo: TipoFaixa.erro), const SizedBox(height: 12)],
        if (c != null && c.ativa) ..._ativa(c) else if (testando) ..._testando() else ..._formulario(),
      ],
    );
  }

  List<Widget> _ativa(ConexaoAbacatePay c) => [
    const Text(
      'Conexão ok',
      key: Key('b04-ok'),
      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 4),
    Text(
      c.taxaPolitica == 'orcamento'
          ? 'Taxa do AbacatePay: desconta do orçamento dos jogos'
          : 'Taxa do AbacatePay: pago eu',
    ),
    const SizedBox(height: 16),
    OutlinedButton(
      key: const Key('b04-desconectar'),
      onPressed: _enviando ? null : _desconectar,
      child: const Text('Desconectar'),
    ),
  ];

  List<Widget> _testando() => [
    Text(
      'Testando conexão… Pague o Pix de teste de ${formatarCentavos(_pix?.valorCt ?? valorPixTesteCt)} para você mesmo.',
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    const SizedBox(height: 8),
    const Text(
      'Assim que o Pix de teste cair na sua conta AbacatePay, a conexão fica ativa.',
      style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
    ),
    if (_pix != null) ...[
      const SizedBox(height: 12),
      SelectableText(_pix!.brCode, key: const Key('b04-pix-teste')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => Clipboard.setData(ClipboardData(text: _pix!.brCode)),
        icon: const Icon(Icons.copy, size: 18),
        label: const Text('Copiar Pix copia e cola'),
      ),
    ],
  ];

  List<Widget> _formulario() {
    final pode = _declarou && _chave.text.trim().isNotEmpty && !_enviando;
    return [
      const RotuloSecao('Como conectar'),
      const Text(
        '1. Crie a conta com seu CPF. '
        '2. Gere uma chave marcando só criar e ler cobrança Pix e criar webhook. '
        '3. Cole a chave.',
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('b04-chave'),
        controller: _chave,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(labelText: 'Chave da API do AbacatePay'),
        onChanged: (_) => setState(() {}),
      ),
      const RotuloSecao('Taxa do AbacatePay'),
      RadioGroup<String>(
        groupValue: _taxa,
        onChanged: (v) => setState(() => _taxa = v ?? _taxa),
        child: const Column(
          children: [
            RadioListTile(key: Key('b04-taxa-organizador'), value: 'organizador', title: Text('Pago eu')),
            RadioListTile(
              key: Key('b04-taxa-orcamento'),
              value: 'orcamento',
              title: Text('Desconta do orçamento dos jogos'),
            ),
          ],
        ),
      ),
      CheckboxListTile(
        key: const Key('b04-declaracao'),
        value: _declarou,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text('Esta chave não tem permissão de saque nem de envio de Pix'),
        onChanged: (v) => setState(() => _declarou = v ?? false),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const Key('b04-conectar'),
        onPressed: pode ? _conectar : null,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: _enviando
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : const Text('Conectar e testar'),
      ),
    ];
  }
}

class _SeloBeta extends StatelessWidget {
  const _SeloBeta();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: CoresCotaCerta.esmeralda, borderRadius: BorderRadius.circular(8)),
    child: const Text(
      'Beta',
      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

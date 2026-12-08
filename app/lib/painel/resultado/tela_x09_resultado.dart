import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../nucleo/erros.dart';
import '../../nucleo/formatacao.dart';
import '../../nucleo/tema.dart';
import 'painel_resultado_repositorio.dart';

/// Painel interno X09 — Resultado manual com dupla confirmação por pessoas diferentes.
class TelaX09Resultado extends ConsumerWidget {
  const TelaX09Resultado({
    super.key,
    required this.concursoId,
    this.tituloConcurso = 'Mega da Virada 2026',
    this.abrirOcorrencias,
  });

  final String concursoId;
  final String tituloConcurso;
  final VoidCallback? abrirOcorrencias;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _X09Corpo(
      concursoId: concursoId,
      tituloConcurso: tituloConcurso,
      abrirOcorrencias: abrirOcorrencias,
    );
  }
}

enum _ModoX09 { lista, propor, confirmarPasso1, confirmarPasso2 }

class _X09Corpo extends ConsumerStatefulWidget {
  const _X09Corpo({
    required this.concursoId,
    required this.tituloConcurso,
    this.abrirOcorrencias,
  });

  final String concursoId;
  final String tituloConcurso;
  final VoidCallback? abrirOcorrencias;

  @override
  ConsumerState<_X09Corpo> createState() => _X09CorpoState();
}

class _X09CorpoState extends ConsumerState<_X09Corpo> {
  _ModoX09 _modo = _ModoX09.lista;
  bool _carregando = true;
  bool _enviando = false;
  List<VersaoResultado> _versoes = const [];
  VersaoResultado? _alvoConfirmacao;

  /// Uma chave por abertura da confirmação: repetir "Confirmar resultado" depois de uma falha
  /// reenvia a mesma ação; abrir a confirmação de novo é outra ação.
  String? _chaveConfirmacao;
  String? _erro;
  String? _avisoSucesso;

  final List<TextEditingController> _dezenasCtrl =
      List.generate(6, (_) => TextEditingController());
  final Map<String, TextEditingController> _ganhadoresCtrl = {
    'sena': TextEditingController(),
    'quina': TextEditingController(),
    'quadra': TextEditingController(),
  };
  final Map<String, TextEditingController> _valorCtrl = {
    'sena': TextEditingController(),
    'quina': TextEditingController(),
    'quadra': TextEditingController(),
  };
  final TextEditingController _motivoCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final c in _dezenasCtrl) {
      c.addListener(_aoDigitar);
    }
    _carregar();
  }

  @override
  void dispose() {
    for (final c in _dezenasCtrl) {
      c.removeListener(_aoDigitar);
      c.dispose();
    }
    for (final c in _ganhadoresCtrl.values) {
      c.dispose();
    }
    for (final c in _valorCtrl.values) {
      c.dispose();
    }
    _motivoCtrl.dispose();
    super.dispose();
  }

  void _aoDigitar() {
    if (mounted) setState(() {});
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final repo = ref.read(painelResultadoRepositorioProvider);
      final versoes = await repo.listar(widget.concursoId);
      if (!mounted) return;
      setState(() {
        _versoes = versoes;
        _carregando = false;
      });
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.mensagem;
        _carregando = false;
      });
    }
  }

  void _limparDezenas() {
    for (final c in _dezenasCtrl) {
      c.clear();
    }
  }

  void _abrirProposta() {
    _limparDezenas();
    for (final c in _ganhadoresCtrl.values) {
      c.clear();
    }
    for (final c in _valorCtrl.values) {
      c.clear();
    }
    _motivoCtrl.clear();
    setState(() {
      _modo = _ModoX09.propor;
      _alvoConfirmacao = null;
      _erro = null;
      _avisoSucesso = null;
    });
  }

  void _abrirConfirmacao(VersaoResultado versao) {
    _limparDezenas();
    setState(() {
      _alvoConfirmacao = versao;
      _chaveConfirmacao = const Uuid().v4();
      _modo = _ModoX09.confirmarPasso1;
      _erro = null;
      _avisoSucesso = null;
    });
  }

  List<int>? _lerDezenasValidas() {
    final vistas = <int>{};
    final lista = <int>[];
    for (final c in _dezenasCtrl) {
      final texto = c.text.trim();
      final n = int.tryParse(texto);
      if (n == null || n < 1 || n > 60 || !vistas.add(n)) {
        return null;
      }
      lista.add(n);
    }
    lista.sort();
    return lista;
  }

  Map<String, dynamic>? _lerFaixasProposta() {
    final faixas = <String, dynamic>{};
    for (final nome in const ['sena', 'quina', 'quadra']) {
      final gTxt = _ganhadoresCtrl[nome]!.text.trim();
      final vTxt = _valorCtrl[nome]!.text.trim();
      if (gTxt.isEmpty && vTxt.isEmpty) continue;
      final ganhadores = int.tryParse(gTxt);
      if (ganhadores == null || ganhadores < 0) return null;
      int? valorCt;
      if (vTxt.isNotEmpty) {
        valorCt = lerCentavos(vTxt);
        if (valorCt == null || valorCt < 0) return null;
      }
      faixas[nome] = {
        'ganhadores': ganhadores,
        'valor_ct': valorCt,
        'base': 'bruto',
      };
    }
    return faixas;
  }

  Future<void> _enviarProposta() async {
    final dezenas = _lerDezenasValidas();
    if (dezenas == null) {
      setState(() => _erro = mensagemDoCodigo('resultado_invalido'));
      return;
    }
    final faixas = _lerFaixasProposta();
    if (faixas == null) {
      setState(() => _erro = mensagemDoCodigo('faixas_invalidas'));
      return;
    }

    setState(() {
      _enviando = true;
      _erro = null;
      _avisoSucesso = null;
    });

    try {
      final repo = ref.read(painelResultadoRepositorioProvider);
      await repo.propor(
        widget.concursoId,
        dezenas,
        faixas,
        motivoDivergencia: _motivoCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _modo = _ModoX09.lista;
        _avisoSucesso = 'Outra pessoa da equipe precisa confirmar.';
      });
      await _carregar();
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = e.mensagem;
      });
    }
  }

  Future<void> _enviarConfirmacao() async {
    final alvo = _alvoConfirmacao;
    final dezenas = _lerDezenasValidas();
    if (alvo == null || dezenas == null) {
      setState(() => _erro = mensagemDoCodigo('resultado_invalido'));
      return;
    }

    setState(() {
      _enviando = true;
      _erro = null;
      _avisoSucesso = null;
    });

    try {
      final repo = ref.read(painelResultadoRepositorioProvider);
      final res = await repo.confirmar(alvo.id, dezenas, alvo.faixas, chave: _chaveConfirmacao);
      if (!mounted) return;
      final mensagem = switch (res.estado) {
        'oficial' => 'Resultado oficial. Os bolões estão sendo conferidos.',
        'divergente' => 'Divergência com a API. Confira o motivo e proponha novamente.',
        _ => 'Outra pessoa da equipe precisa confirmar.',
      };
      setState(() {
        _enviando = false;
        _modo = _ModoX09.lista;
        _alvoConfirmacao = null;
        _avisoSucesso = mensagem;
      });
      await _carregar();
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = e.mensagem;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('X09 · ${widget.tituloConcurso}', maxLines: 2, style: const TextStyle(fontSize: 16)),
        actions: [
          if (widget.abrirOcorrencias != null)
            TextButton(
              onPressed: widget.abrirOcorrencias,
              child: const Text('Ocorrências'),
            ),
        ],
        leading: _modo == _ModoX09.lista
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _enviando
                    ? null
                    : () => setState(() {
                          _modo = _ModoX09.lista;
                          _alvoConfirmacao = null;
                          _erro = null;
                        }),
              ),
      ),
      body: SafeArea(
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_avisoSucesso != null) ...[
                      Card(
                        color: CoresCotaCerta.menta.withValues(alpha: 0.25),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            _avisoSucesso!,
                            style: const TextStyle(
                              color: CoresCotaCerta.tinta,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_erro != null) ...[
                      Card(
                        color: CoresCotaCerta.vermelho.withValues(alpha: 0.1),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            _erro!,
                            style: const TextStyle(
                              color: CoresCotaCerta.vermelho,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    switch (_modo) {
                      _ModoX09.lista => _buildLista(),
                      _ModoX09.propor => _buildPropor(),
                      _ModoX09.confirmarPasso1 => _buildConfirmarPasso1(),
                      _ModoX09.confirmarPasso2 => _buildConfirmarPasso2(),
                    },
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildLista() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: _abrirProposta,
          child: const Text('Propor resultado'),
        ),
        const SizedBox(height: 20),
        if (_versoes.isEmpty)
          const Text('Nenhuma versão registrada para este concurso.')
        else
          for (final v in _versoes)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Versão ${v.versao} · ${v.estado} · ${v.origem}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text('Confirmações: ${v.confirmacoes}'),
                    if (v.dezenas != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Dezenas: ${v.dezenas!.map((d) => d.toString().padLeft(2, '0')).join(' ')}',
                      ),
                    ],
                    if (v.estado == 'provisorio' && !v.confirmadoPeloOperador) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => _abrirConfirmacao(v),
                        child: const Text('Confirmar'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }

  /// Abaixo desta largura, dezenas viram grade 3×2 e cada faixa põe o nome acima dos campos (PGX-417).
  static const _larguraEstreita = 480.0;

  Widget _buildCamposDezenas() {
    return LayoutBuilder(
      builder: (context, c) {
        final porLinha = c.maxWidth < _larguraEstreita ? 3 : 6;
        return Column(
          children: [
            for (var inicio = 0; inicio < 6; inicio += porLinha) ...[
              if (inicio > 0) const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = inicio; i < inicio + porLinha; i++) ...[
                    if (i > inicio) const SizedBox(width: 8),
                    Expanded(child: _campoDezena(i)),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _campoDezena(int i) {
    return TextField(
              controller: _dezenasCtrl[i],
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              decoration: InputDecoration(
                labelText: 'D${i + 1}',
                border: const OutlineInputBorder(),
              ),
            );
  }

  Widget _buildPropor() {
    final temDivergenciaApi = _versoes.any(
      (v) => v.estado == 'divergente' || v.origem.startsWith('api_'),
    );
    final valido = _lerDezenasValidas() != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Digite as dezenas como estão na fonte oficial.',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        _buildCamposDezenas(),
        const SizedBox(height: 20),
        const Text('Faixas (opcional se ainda não saiu o rateio)'),
        const SizedBox(height: 8),
        for (final faixa in const [('sena', 'Sena'), ('quina', 'Quina'), ('quadra', 'Quadra')])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LayoutBuilder(builder: (context, c) {
              final estreita = c.maxWidth < _larguraEstreita;
              final campos = Row(
              children: [
                if (!estreita) SizedBox(width: 68, child: Text(faixa.$2)),
                Expanded(
                  child: TextField(
                    controller: _ganhadoresCtrl[faixa.$1],
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Ganhadores',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _valorCtrl[faixa.$1],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Valor (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            );
              if (!estreita) return campos;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(faixa.$2), const SizedBox(height: 6), campos],
              );
            }),
          ),
        if (temDivergenciaApi) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _motivoCtrl,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Motivo da divergência com a API (se aplicável)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: (!_enviando && valido) ? _enviarProposta : null,
          child: Text(_enviando ? 'Enviando...' : 'Propor resultado'),
        ),
      ],
    );
  }

  Widget _buildConfirmarPasso1() {
    final valido = _lerDezenasValidas() != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Digite as dezenas como estão na fonte oficial.',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        _buildCamposDezenas(),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: valido
              ? () => setState(() {
                    _erro = null;
                    _modo = _ModoX09.confirmarPasso2;
                  })
              : null,
          child: const Text('Continuar'),
        ),
      ],
    );
  }

  Widget _buildConfirmarPasso2() {
    final alvo = _alvoConfirmacao!;
    final faixas = alvo.faixas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Confira as faixas propostas com a fonte oficial antes de confirmar.',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        if (faixas.isEmpty)
          const Text('Sem rateio por faixa nesta versão.')
        else
          for (final nome in const ['sena', 'quina', 'quadra'])
            if (faixas[nome] is Map<String, dynamic>)
              _linhaFaixa(nome, faixas[nome] as Map<String, dynamic>),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _enviando ? null : _enviarConfirmacao,
          child: Text(_enviando ? 'Confirmando...' : 'Confirmar resultado'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _enviando
              ? null
              : () => setState(() {
                    _modo = _ModoX09.confirmarPasso1;
                  }),
          child: const Text('Revisar dezenas'),
        ),
      ],
    );
  }

  Widget _linhaFaixa(String nome, Map<String, dynamic> dados) {
    final rotulo = switch (nome) {
      'sena' => 'Sena',
      'quina' => 'Quina',
      _ => 'Quadra',
    };
    final ganhadores = (dados['ganhadores'] as num?)?.toInt() ?? 0;
    final valorCt = (dados['valor_ct'] as num?)?.toInt();
    final valorTxt = valorCt != null ? formatarCentavos(valorCt) : 'Aguardando valor';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('$rotulo: $ganhadores ganhadores · $valorTxt'),
    );
  }
}

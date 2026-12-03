import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../estado/pagamentos_providers.dart';

/// Tela mínima "Trocar chave Pix" (`/bolao/:id/chave-pix`, D-13.7, D-13.24).
/// Permitida apenas até o fechamento; exige confirmação forte e avisa todos os participantes.
class TelaTrocarChavePix extends ConsumerStatefulWidget {
  const TelaTrocarChavePix({
    super.key,
    required this.bolaoId,
    this.bloqueada = false,
  });

  final String bolaoId;
  final bool bloqueada;

  @override
  ConsumerState<TelaTrocarChavePix> createState() => _TelaTrocarChavePixState();
}

class _TelaTrocarChavePixState extends ConsumerState<TelaTrocarChavePix> {
  static const _tipos = [
    ('email', 'E-mail'),
    ('celular', 'Celular'),
    ('cpf', 'CPF'),
    ('cnpj', 'CNPJ'),
    ('aleatoria', 'Chave aleatória'),
  ];

  String _tipo = 'email';
  final _chave = TextEditingController();
  final _confirmarChave = TextEditingController();
  final _nomeRecebedor = TextEditingController();
  final _motivo = TextEditingController();

  bool _enviando = false;
  late bool _bloqueada;
  String? _erro;
  String? _sucessoMascara;

  /// Uma chave por ação, reenviada se a pessoa repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  @override
  void initState() {
    super.initState();
    _bloqueada = widget.bloqueada;
  }

  @override
  void dispose() {
    _chave.dispose();
    _confirmarChave.dispose();
    _nomeRecebedor.dispose();
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final chave = _chave.text.trim();
    final confirmacao = _confirmarChave.text.trim();
    final nome = _nomeRecebedor.text.trim();
    final motivo = _motivo.text.trim();

    if (chave.isEmpty || chave != confirmacao) {
      setState(() => _erro = 'Digite a mesma chave nos dois campos para confirmar.');
      return;
    }
    if (nome.length < 2) {
      setState(() => _erro = mensagemDoCodigo('nome_recebedor_invalido'));
      return;
    }
    if (motivo.isEmpty) {
      setState(() => _erro = mensagemDoCodigo('motivo_obrigatorio'));
      return;
    }

    setState(() {
      _enviando = true;
      _erro = null;
      _sucessoMascara = null;
    });
    final acao = 'alterar_recebedor:$_tipo:$chave:$nome:$motivo';
    try {
      final res = await ref.read(pagamentosRepositorioProvider).alterarRecebedor(
            bolaoId: widget.bolaoId,
            tipo: _tipo,
            chave: chave,
            nome: nome,
            motivo: motivo,
            chaveComando: _chaves.para(acao),
          );
      _chaves.concluir(acao);
      if (!mounted) return;
      setState(() => _sucessoMascara = res['mascara'] as String?);
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.codigo == 'chave_pix_bloqueada_apos_fechamento' || e.codigo == 'estado_invalido') {
          _bloqueada = true;
        }
        _erro = e.mensagem;
      });
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trocar chave Pix')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_bloqueada)
                Card(
                  color: CoresCotaCerta.vermelho.withValues(alpha: 0.1),
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'A chave não pode mais ser trocada',
                      style: TextStyle(color: CoresCotaCerta.vermelho, fontWeight: FontWeight.w600),
                    ),
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: CoresCotaCerta.ouro.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Todos os participantes serão avisados agora com o alerta de troca de chave.',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _tipo,
                  decoration: const InputDecoration(labelText: 'Tipo de chave'),
                  items: [
                    for (final t in _tipos) DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _tipo = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('campo_chave'),
                  controller: _chave,
                  decoration: const InputDecoration(labelText: 'Nova chave Pix'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('campo_confirmar_chave'),
                  controller: _confirmarChave,
                  decoration: const InputDecoration(labelText: 'Digite a nova chave de novo'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('campo_nome_recebedor'),
                  controller: _nomeRecebedor,
                  decoration: const InputDecoration(labelText: 'Nome do recebedor'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('campo_motivo'),
                  controller: _motivo,
                  decoration: const InputDecoration(labelText: 'Motivo da troca'),
                ),
                if (_erro != null) ...[
                  const SizedBox(height: 12),
                  Text(_erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
                ],
                if (_sucessoMascara != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Chave atualizada para $_sucessoMascara. Todos os participantes foram avisados.',
                    style: const TextStyle(color: CoresCotaCerta.esmeralda, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _enviando ? null : _salvar,
                  child: Text(_enviando ? 'Salvando...' : 'Confirmar troca de chave'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

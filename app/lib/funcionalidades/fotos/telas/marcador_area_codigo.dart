import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';

/// Arrasta um retângulo sobre a imagem do bilhete e devolve a [AreaCodigo] normalizada (0..1)
/// com prévia visual borrada antes do envio.
class MarcadorAreaCodigo extends StatefulWidget {
  const MarcadorAreaCodigo({super.key, required this.bytes, required this.area, required this.onChanged});

  final Uint8List bytes;
  final AreaCodigo? area;
  final ValueChanged<AreaCodigo> onChanged;

  @override
  State<MarcadorAreaCodigo> createState() => _MarcadorAreaCodigoState();
}

class _MarcadorAreaCodigoState extends State<MarcadorAreaCodigo> {
  Offset? _inicio;

  void _atualizar(Offset local, Size tamanho) {
    if (tamanho.width <= 0 || tamanho.height <= 0 || _inicio == null) return;
    final ax = (_inicio!.dx / tamanho.width).clamp(0.0, 1.0);
    final ay = (_inicio!.dy / tamanho.height).clamp(0.0, 1.0);
    final bx = (local.dx / tamanho.width).clamp(0.0, 1.0);
    final by = (local.dy / tamanho.height).clamp(0.0, 1.0);

    final x = math.min(ax, bx);
    final y = math.min(ay, by);
    final largura = (bx - ax).abs();
    final altura = (by - ay).abs();

    if (largura > 0.01 && altura > 0.01) {
      widget.onChanged(AreaCodigo(x: x, y: y, largura: largura, altura: altura));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 280),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tamanho = Size(constraints.maxWidth, constraints.maxHeight);
            // PGX-459: rótulo para o leitor de tela, que não vê o gesto de arrastar.
            return Semantics(
              label: widget.area == null ? 'Foto do bilhete. Arraste sobre o código do bilhete para escondê-lo.' : 'Foto do bilhete com a área do código coberta. Arraste sobre o código do bilhete para marcar de novo.',
              image: true,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    _inicio = event.localPosition;
                  },
                  onPointerMove: (event) => _atualizar(event.localPosition, tamanho),
                  onPointerUp: (_) => _inicio = null,
                  onPointerCancel: (_) => _inicio = null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: CoresCotaCerta.tinta,
                        child: Image.memory(
                          widget.bytes,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(
                            child: Text('Prévia da foto selecionada', style: TextStyle(color: CoresCotaCerta.papel)),
                          ),
                        ),
                      ),
                      if (widget.area case final area?)
                        Positioned(
                          left: area.x * tamanho.width,
                          top: area.y * tamanho.height,
                          width: area.largura * tamanho.width,
                          height: area.altura * tamanho.height,
                          child: CustomPaint(
                            painter: _MosaicoBorraoPainter(),
                            child: Container(
                              decoration: BoxDecoration(border: Border.all(color: CoresCotaCerta.ouro, width: 2)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MosaicoBorraoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const passo = 10.0;
    final tintaClara = Paint()..color = const Color(0xEE2B3A35);
    final tintaEscura = Paint()..color = const Color(0xEE18231F);
    var linha = 0;
    for (double y = 0; y < size.height; y += passo) {
      var col = 0;
      for (double x = 0; x < size.width; x += passo) {
        final rect = Rect.fromLTWH(x, y, math.min(passo, size.width - x), math.min(passo, size.height - y));
        canvas.drawRect(rect, (linha + col).isEven ? tintaClara : tintaEscura);
        col++;
      }
      linha++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

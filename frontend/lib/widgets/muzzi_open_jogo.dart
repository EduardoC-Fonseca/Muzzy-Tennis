import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/personagem_muzzi.dart';

/// Partida do easter egg "Muzzi Open": tênis visto de lado, jogador contra o
/// computador. O jogador só se move (setas, A/D ou botões na tela); a raquetada
/// sai sozinha quando a bola chega perto. Pontuação de tênis, melhor de 3 games.
class MuzziOpenJogo extends StatefulWidget {
  final PersonagemMuzzi jogador;
  final PersonagemMuzzi adversario;
  final VoidCallback onTrocarPersonagem;

  const MuzziOpenJogo({
    super.key,
    required this.jogador,
    required this.adversario,
    required this.onTrocarPersonagem,
  });

  @override
  State<MuzziOpenJogo> createState() => _MuzziOpenJogoState();
}

enum _Fase { saque, rali, ponto, fim }

// Mundo do jogo em unidades lógicas; a tela escala tudo com FittedBox.
const double _largura = 800;
const double _altura = 420;
const double _chao = 360;
const double _redeX = 400;
const double _redeTopo = 292;
const double _gravidade = 900;
const double _alturaPersonagem = 130;
const double _larguraPersonagem = _alturaPersonagem * 150 / 170;
const double _alcance = 58;
const int _gamesParaVencer = 2;

class _Bola {
  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
}

class _MuzziOpenJogoState extends State<MuzziOpenJogo> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _aleatorio = Random();
  final _foco = FocusNode();

  Duration _ultimoTick = Duration.zero;

  // Lado 0 = jogador (esquerda), lado 1 = computador (direita).
  final _x = <double>[200, 600];
  final _balanco = <double>[0, 0];
  final _pontos = <int>[0, 0];
  final _games = <int>[0, 0];

  final _bola = _Bola();
  _Fase _fase = _Fase.saque;
  double _tempoFase = 0;
  int _sacador = 0;
  int _ultimoQueBateu = 0;
  final _quiquesNoLado = <int>[0, 0];
  double _alvoComputador = 600;
  String _mensagem = '';

  bool _toqueEsquerda = false;
  bool _toqueDireita = false;

  PersonagemMuzzi _personagem(int lado) => lado == 0 ? widget.jogador : widget.adversario;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _novaPartida();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _novaPartida() {
    _pontos[0] = _pontos[1] = 0;
    _games[0] = _games[1] = 0;
    _sacador = 0;
    _prepararSaque();
  }

  void _prepararSaque() {
    _x[0] = 160;
    _x[1] = 640;
    _quiquesNoLado[0] = _quiquesNoLado[1] = 0;
    _fase = _Fase.saque;
    _tempoFase = 0;
    _mensagem = _sacador == 0 ? 'Seu saque' : 'Saque de ${widget.adversario.nome}';
    _posicionarBolaNoSacador();
  }

  void _posicionarBolaNoSacador() {
    final lado = _sacador == 0 ? 1.0 : -1.0;
    _bola
      ..x = _x[_sacador] + lado * 24
      ..y = _chao - 150
      ..vx = 0
      ..vy = 0;
  }

  // ------------------------------------------------------------- laço

  void _tick(Duration agora) {
    final dt = ((agora - _ultimoTick).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _ultimoTick = agora;
    if (dt == 0) return;

    setState(() {
      _tempoFase += dt;
      for (var lado = 0; lado < 2; lado++) {
        _balanco[lado] = max(0.0, _balanco[lado] - dt);
      }

      switch (_fase) {
        case _Fase.saque:
          _moverJogador(dt);
          _posicionarBolaNoSacador();
          if (_tempoFase > 1.0) _rebater(_sacador);
        case _Fase.rali:
          _moverJogador(dt);
          _moverComputador(dt);
          _moverBola(dt);
          if (_fase == _Fase.rali) {
            _tentarRebater(0);
            _tentarRebater(1);
          }
        case _Fase.ponto:
          _moverBola(dt, apenasVisual: true);
          if (_tempoFase > 1.4) _prepararSaque();
        case _Fase.fim:
          break;
      }
    });
  }

  double _velocidade(int lado) {
    final base = lado == 0 ? 250.0 : 190.0;
    return base + 30.0 * _personagem(lado).velocidade;
  }

  void _moverJogador(double dt) {
    final teclas = HardwareKeyboard.instance.logicalKeysPressed;
    final esquerda = _toqueEsquerda ||
        teclas.contains(LogicalKeyboardKey.arrowLeft) ||
        teclas.contains(LogicalKeyboardKey.keyA);
    final direita = _toqueDireita ||
        teclas.contains(LogicalKeyboardKey.arrowRight) ||
        teclas.contains(LogicalKeyboardKey.keyD);
    var direcao = 0.0;
    if (esquerda) direcao -= 1;
    if (direita) direcao += 1;
    _x[0] = (_x[0] + direcao * _velocidade(0) * dt).clamp(30.0, _redeX - 30);
  }

  void _moverComputador(double dt) {
    // Vai para onde a bola deve chegar; quando ela está indo para o outro lado,
    // volta para o meio da sua quadra.
    final alvo = _ultimoQueBateu == 0 ? _alvoComputador : 620.0;
    final diferenca = alvo - _x[1];
    final passo = _velocidade(1) * dt;
    _x[1] += diferenca.abs() <= passo ? diferenca : passo * diferenca.sign;
    _x[1] = _x[1].clamp(_redeX + 30, _largura - 30);
  }

  void _moverBola(double dt, {bool apenasVisual = false}) {
    final xAnterior = _bola.x;
    _bola.vy += _gravidade * dt;
    _bola.x += _bola.vx * dt;
    _bola.y += _bola.vy * dt;

    if (apenasVisual) {
      if (_bola.y >= _chao) {
        _bola.y = _chao;
        _bola.vy = -_bola.vy * 0.5;
        _bola.vx *= 0.7;
      }
      return;
    }

    // Bateu na rede.
    final cruzouRede = (xAnterior - _redeX).sign != (_bola.x - _redeX).sign;
    if (cruzouRede) {
      if (_bola.y > _redeTopo) {
        _bola.x = xAnterior;
        _bola.vx = -_bola.vx * 0.2;
        _marcarPonto(1 - _ultimoQueBateu, 'Na rede!');
        return;
      }
      _quiquesNoLado[0] = _quiquesNoLado[1] = 0;
    }

    // Quique no chão.
    if (_bola.y >= _chao && _bola.vy > 0) {
      _bola.y = _chao;
      _bola.vy = -_bola.vy * 0.7;
      final lado = _bola.x < _redeX ? 0 : 1;
      if (lado == _ultimoQueBateu) {
        _marcarPonto(1 - _ultimoQueBateu, 'Não passou da rede!');
        return;
      }
      final primeiroQuique = _quiquesNoLado[lado] == 0;
      if (primeiroQuique && (_bola.x < 20 || _bola.x > _largura - 20)) {
        _marcarPonto(1 - _ultimoQueBateu, 'Fora!');
        return;
      }
      _quiquesNoLado[lado]++;
      if (_quiquesNoLado[lado] >= 2) {
        _marcarPonto(_ultimoQueBateu, 'Dois quiques!');
        return;
      }
    }

    // Saiu da tela pelos lados.
    if (_bola.x < -30 || _bola.x > _largura + 30) {
      final recebedor = 1 - _ultimoQueBateu;
      if (_quiquesNoLado[recebedor] > 0) {
        _marcarPonto(_ultimoQueBateu, 'Não alcançou!');
      } else {
        _marcarPonto(recebedor, 'Fora!');
      }
    }
  }

  void _tentarRebater(int lado) {
    if (_ultimoQueBateu == lado) return;
    final noLado = lado == 0 ? _bola.x < _redeX : _bola.x > _redeX;
    if (!noLado) return;
    final alcance = lado == 0 ? _alcance : _alcance - 6;
    final perto = (_bola.x - _x[lado]).abs() < alcance &&
        _bola.y > _chao - _alturaPersonagem - 20 &&
        _bola.y < _chao - 4;
    if (perto) _rebater(lado);
  }

  /// Rebate a bola para um ponto do outro lado, calculando a parábola para
  /// cair ali no tempo de voo escolhido.
  void _rebater(int lado) {
    final forca = _personagem(lado).forca;
    final alvo = lado == 0
        ? 470 + _aleatorio.nextDouble() * 260
        : 70 + _aleatorio.nextDouble() * 260;
    var tempo = 1.55 - 0.08 * forca + _aleatorio.nextDouble() * 0.15;
    final x0 = _bola.x;
    final y0 = min(_bola.y, _chao - 20);

    double vx = 0;
    double vy = 0;
    // Aumenta o tempo de voo até a bola passar por cima da rede com folga.
    for (var tentativa = 0; tentativa < 10; tentativa++) {
      vx = (alvo - x0) / tempo;
      vy = (_chao - y0 - 0.5 * _gravidade * tempo * tempo) / tempo;
      final tRede = (_redeX - x0) / vx;
      final yRede = y0 + vy * tRede + 0.5 * _gravidade * tRede * tRede;
      if (yRede < _redeTopo - 25) break;
      tempo += 0.1;
    }

    _bola
      ..y = y0
      ..vx = vx
      ..vy = vy;
    _ultimoQueBateu = lado;
    _quiquesNoLado[0] = _quiquesNoLado[1] = 0;
    _balanco[lado] = 0.25;
    if (lado == 0) {
      // O computador mira um pouco além do quique, com um erro que deixa o
      // jogo ganhável.
      final erro = (_aleatorio.nextDouble() - 0.5) * 110;
      _alvoComputador = (alvo + 70 + erro).clamp(_redeX + 30, _largura - 30);
    }
    if (_fase == _Fase.saque) {
      _fase = _Fase.rali;
      _tempoFase = 0;
      _mensagem = '';
    }
  }

  // ------------------------------------------------------------ placar

  void _marcarPonto(int vencedor, String motivo) {
    _pontos[vencedor]++;
    final perdedor = 1 - vencedor;
    final venceuGame = _pontos[vencedor] >= 4 && _pontos[vencedor] - _pontos[perdedor] >= 2;
    if (venceuGame) {
      _games[vencedor]++;
      _pontos[0] = _pontos[1] = 0;
      _sacador = 1 - _sacador;
      if (_games[vencedor] >= _gamesParaVencer) {
        _fase = _Fase.fim;
        _mensagem = vencedor == 0 ? 'Você venceu o Muzzi Open!' : '${widget.adversario.nome} venceu!';
        return;
      }
      _mensagem = 'Game de ${_personagem(vencedor).nome}! $motivo';
    } else {
      _mensagem = '$motivo Ponto de ${_personagem(vencedor).nome}';
    }
    _fase = _Fase.ponto;
    _tempoFase = 0;
  }

  String _placarGame() {
    const nomes = ['0', '15', '30', '40'];
    final a = _pontos[0];
    final b = _pontos[1];
    if (a >= 3 && b >= 3) {
      if (a == b) return 'Iguais';
      return a > b ? 'Vantagem ${widget.jogador.nome}' : 'Vantagem ${widget.adversario.nome}';
    }
    return '${nomes[min(a, 3)]} × ${nomes[min(b, 3)]}';
  }

  // ------------------------------------------------------------- tela

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _foco,
      autofocus: true,
      onKeyEvent: (node, evento) {
        final teclasDoJogo = {
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.space,
        };
        return teclasDoJogo.contains(evento.logicalKey)
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      },
      child: Column(
        children: [
          _placar(),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: _largura / _altura,
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: _largura,
                  height: _altura,
                  child: _quadra(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _controles(),
        ],
      ),
    );
  }

  Widget _placar() {
    Widget linha(int lado) {
      final personagem = _personagem(lado);
      final sacando = _sacador == lado && _fase != _Fase.fim;
      return Row(
        children: [
          Icon(
            Icons.sports_tennis,
            size: 16,
            color: sacando ? AppTheme.verdeMuzziTennis : Colors.transparent,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              lado == 0 ? '${personagem.nome} (você)' : personagem.nome,
              style: GoogleFonts.barlowCondensed(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.textoBranco,
              ),
            ),
          ),
          for (var g = 0; g < _gamesParaVencer; g++)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                g < _games[lado] ? Icons.circle : Icons.circle_outlined,
                size: 14,
                color: AppTheme.verdeMuzziTennis,
              ),
            ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Row(
        children: [
          Expanded(child: Column(children: [linha(0), const SizedBox(height: 4), linha(1)])),
          const SizedBox(width: 16),
          Text(
            _placarGame(),
            style: GoogleFonts.barlowCondensed(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppTheme.verdeMuzziTennis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _quadra() {
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(child: CustomPaint(painter: _QuadraPainter(_bola, _fase != _Fase.fim))),
        _personagemNaQuadra(0),
        _personagemNaQuadra(1),
        if (_mensagem.isNotEmpty && _fase != _Fase.fim)
          Positioned(
            top: 24,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.fundoPreto.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.verdeMuzziTennis),
                ),
                child: Text(
                  _mensagem.toUpperCase(),
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: AppTheme.textoBranco,
                  ),
                ),
              ),
            ),
          ),
        if (_fase == _Fase.fim) _telaFinal(),
      ],
    );
  }

  Widget _personagemNaQuadra(int lado) {
    final progresso = _balanco[lado] / 0.25;
    final angulo = sin(progresso * pi) * 0.45 * (lado == 0 ? 1 : -1);
    Widget figura = SvgPicture.asset(
      _personagem(lado).asset,
      width: _larguraPersonagem,
      height: _alturaPersonagem,
    );
    if (lado == 1) figura = Transform.flip(flipX: true, child: figura);
    return Positioned(
      left: _x[lado] - _larguraPersonagem / 2,
      top: _chao - _alturaPersonagem + 4,
      width: _larguraPersonagem,
      height: _alturaPersonagem,
      child: Transform.rotate(
        angle: angulo,
        alignment: Alignment.bottomCenter,
        child: figura,
      ),
    );
  }

  Widget _telaFinal() {
    final venceu = _games[0] > _games[1];
    return Positioned.fill(
      child: ColoredBox(
        color: AppTheme.fundoPreto.withValues(alpha: 0.7),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                venceu ? Icons.emoji_events_outlined : Icons.sports_tennis,
                size: 56,
                color: AppTheme.verdeMuzziTennis,
              ),
              const SizedBox(height: 12),
              Text(
                _mensagem.toUpperCase(),
                textAlign: TextAlign.center,
                style: GoogleFonts.barlowCondensed(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textoBranco,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton(
                    onPressed: () => setState(_novaPartida),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.verdeMuzziTennis,
                      foregroundColor: AppTheme.fundoPreto,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      textStyle: GoogleFonts.barlowCondensed(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('REVANCHE'),
                  ),
                  const SizedBox(width: 16),
                  OutlinedButton(
                    onPressed: widget.onTrocarPersonagem,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textoBranco,
                      side: const BorderSide(color: AppTheme.verdeMuzziTennis),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      textStyle: GoogleFonts.barlowCondensed(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('TROCAR PERSONAGEM'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controles() {
    Widget botao(IconData icone, bool esquerda) {
      return Listener(
        onPointerDown: (_) => setState(() {
          if (esquerda) {
            _toqueEsquerda = true;
          } else {
            _toqueDireita = true;
          }
        }),
        onPointerUp: (_) => setState(() {
          if (esquerda) {
            _toqueEsquerda = false;
          } else {
            _toqueDireita = false;
          }
        }),
        onPointerCancel: (_) => setState(() {
          _toqueEsquerda = false;
          _toqueDireita = false;
        }),
        child: Container(
          width: 88,
          height: 56,
          decoration: BoxDecoration(
            color: AppTheme.superficiePreta,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.bordaPreta),
          ),
          child: Icon(icone, size: 32, color: AppTheme.textoBranco),
        ),
      );
    }

    return Row(
      children: [
        botao(Icons.arrow_back_rounded, true),
        const SizedBox(width: 12),
        botao(Icons.arrow_forward_rounded, false),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            'Mova-se com ← → (ou A e D). A raquetada sai sozinha quando a bola chega '
            'perto. Melhor de 3 games.',
            style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza, height: 1.4),
          ),
        ),
      ],
    );
  }
}

/// Fundo, quadra, rede e bola.
class _QuadraPainter extends CustomPainter {
  final _Bola bola;
  final bool mostrarBola;

  _QuadraPainter(this.bola, this.mostrarBola);

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint();

    pincel.color = AppTheme.fundoPreto;
    canvas.drawRect(Offset.zero & size, pincel);

    // Arquibancada ao fundo, com faixas.
    pincel.color = AppTheme.superficiePreta;
    canvas.drawRect(const Rect.fromLTWH(0, 150, _largura, _chao - 150), pincel);
    pincel.color = AppTheme.bordaPreta;
    for (var y = 170.0; y < _chao; y += 40) {
      canvas.drawRect(Rect.fromLTWH(0, y, _largura, 2), pincel);
    }

    // Piso da quadra e linhas.
    pincel.color = const Color(0xFF3A631B);
    canvas.drawRect(const Rect.fromLTWH(0, _chao, _largura, _altura - _chao), pincel);
    pincel.color = const Color(0xFFE6F4DB);
    canvas.drawRect(const Rect.fromLTWH(20, _chao, _largura - 40, 3), pincel);
    canvas.drawRect(const Rect.fromLTWH(18, _chao, 3, 30), pincel);
    canvas.drawRect(const Rect.fromLTWH(_largura - 21, _chao, 3, 30), pincel);

    // Rede.
    pincel.color = const Color(0xFF8A9099);
    canvas.drawRect(const Rect.fromLTWH(_redeX - 3, _redeTopo - 6, 6, _chao - _redeTopo + 6), pincel);
    final malha = Paint()
      ..color = const Color(0x99F0F1F3)
      ..strokeWidth = 1;
    for (var y = _redeTopo; y < _chao; y += 8) {
      canvas.drawLine(Offset(_redeX - 2, y), Offset(_redeX + 2, y), malha);
    }
    pincel.color = const Color(0xFFF0F1F3);
    canvas.drawRect(const Rect.fromLTWH(_redeX - 5, _redeTopo - 6, 10, 5), pincel);

    if (!mostrarBola) return;

    // Sombra e bola.
    final distancia = ((_chao - bola.y) / 200).clamp(0.0, 1.0);
    pincel.color = Colors.black.withValues(alpha: 0.35 * (1 - distancia * 0.6));
    canvas.drawOval(
      Rect.fromCenter(center: Offset(bola.x, _chao + 4), width: 18 - distancia * 8, height: 5),
      pincel,
    );
    pincel.color = const Color(0xFFD4F04A);
    canvas.drawCircle(Offset(bola.x, bola.y - 7), 7, pincel);
    final costura = Paint()
      ..color = const Color(0xFFF0F1F3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(bola.x - 5, bola.y - 7), radius: 6),
      -0.9,
      1.8,
      false,
      costura,
    );
  }

  @override
  bool shouldRepaint(covariant _QuadraPainter oldDelegate) => true;
}

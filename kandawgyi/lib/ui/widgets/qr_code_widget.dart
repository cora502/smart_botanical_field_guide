import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Pure-Dart ISO/IEC 18004 QR Code (Byte mode, ECC Level M, Versions 1–6).
class QrCodeMatrix {
  QrCodeMatrix._(this.modules);

  final List<List<int>> modules;
  int get size => modules.length;

  static final List<int> _gfExp = _buildGfExp();
  static final List<int> _gfLog = _buildGfLog(_gfExp);

  // Version -> (totalDataCodewords, eccPerBlock, numBlocks, alignmentCenters)
  static const Map<int, (int, int, int, List<int>)> _specsM = {
    1: (16, 10, 1, []),
    2: (28, 16, 1, [6, 18]),
    3: (44, 26, 1, [6, 22]),
    4: (64, 18, 2, [6, 26]),
    5: (86, 24, 2, [6, 30]),
    6: (108, 16, 4, [6, 34]),
  };

  static List<int> _buildGfExp() {
    final exp = List<int>.filled(512, 0);
    var x = 1;
    for (var i = 0; i < 255; i++) {
      exp[i] = x;
      x <<= 1;
      if ((x & 0x100) != 0) x ^= 0x11D;
    }
    for (var i = 255; i < 512; i++) {
      exp[i] = exp[i - 255];
    }
    return exp;
  }

  static List<int> _buildGfLog(List<int> exp) {
    final log = List<int>.filled(256, 0);
    for (var i = 0; i < 255; i++) {
      log[exp[i]] = i;
    }
    return log;
  }

  static int _gfMul(int a, int b) =>
      (a == 0 || b == 0) ? 0 : _gfExp[_gfLog[a] + _gfLog[b]];

  static List<int> _rsGenerator(int degree) {
    var poly = <int>[1];
    for (var i = 0; i < degree; i++) {
      final next = List<int>.filled(poly.length + 1, 0);
      final factor = _gfExp[i];
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= _gfMul(poly[j], factor);
      }
      poly = next;
    }
    return poly;
  }

  static List<int> _rsRemainder(List<int> data, int eccLen) {
    final gen = _rsGenerator(eccLen);
    final res = <int>[...data, ...List<int>.filled(eccLen, 0)];
    for (var i = 0; i < data.length; i++) {
      final coef = res[i];
      if (coef != 0) {
        for (var j = 1; j < gen.length; j++) {
          res[i + j] ^= _gfMul(gen[j], coef);
        }
      }
    }
    return res.sublist(data.length);
  }

  static (int, List<int>) _encodeData(List<int> payload) {
    final length = payload.length;
    int? version;
    for (final entry in _specsM.entries) {
      if (2 + length <= entry.value.$1) {
        version = entry.key;
        break;
      }
    }
    if (version == null) {
      throw ArgumentError('QR payload too long for Versions 1-6 (M).');
    }

    final (dataCw, eccPerBlock, numBlocks, _) = _specsM[version]!;
    final bits = <int>[];
    void pushBits(int val, int count) {
      for (var s = count - 1; s >= 0; s--) {
        bits.add((val >> s) & 1);
      }
    }

    pushBits(0x4, 4); // Byte mode
    pushBits(length, 8);
    for (final b in payload) {
      pushBits(b, 8);
    }

    final maxBits = dataCw * 8;
    pushBits(0, math.min(4, maxBits - bits.length));
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final codewords = <int>[];
    for (var i = 0; i < bits.length; i += 8) {
      var cw = 0;
      for (var j = 0; j < 8; j++) {
        cw = (cw << 1) | bits[i + j];
      }
      codewords.add(cw);
    }
    const padBytes = [0xEC, 0x11];
    var pIdx = 0;
    while (codewords.length < dataCw) {
      codewords.add(padBytes[pIdx % 2]);
      pIdx++;
    }

    final blockSize = dataCw ~/ numBlocks;
    final remainder = dataCw % numBlocks;
    final dataBlocks = <List<int>>[];
    final eccBlocks = <List<int>>[];
    var pos = 0;
    for (var b = 0; b < numBlocks; b++) {
      final size = blockSize + (b >= numBlocks - remainder ? 1 : 0);
      final blk = codewords.sublist(pos, pos + size);
      pos += size;
      dataBlocks.add(blk);
      eccBlocks.add(_rsRemainder(blk, eccPerBlock));
    }

    final interleaved = <int>[];
    final maxLen = dataBlocks.map((b) => b.length).reduce(math.max);
    for (var i = 0; i < maxLen; i++) {
      for (final blk in dataBlocks) {
        if (i < blk.length) interleaved.add(blk[i]);
      }
    }
    for (var i = 0; i < eccPerBlock; i++) {
      for (final blk in eccBlocks) {
        interleaved.add(blk[i]);
      }
    }
    return (version, interleaved);
  }

  static int _formatBitsM(int mask) {
    final data = (0x0 << 3) | mask;
    var rem = data << 10;
    const gen = 0x537;
    for (var i = 4; i >= 0; i--) {
      if ((rem & (1 << (i + 10))) != 0) rem ^= gen << i;
    }
    return ((data << 10) | rem) ^ 0x5412;
  }

  static int _penalty(List<List<int>> mat) {
    final n = mat.length;
    var score = 0;
    for (var r = 0; r < n; r++) {
      var runC = mat[r][0], runL = 1;
      for (var c = 1; c < n; c++) {
        if (mat[r][c] == runC) {
          runL++;
        } else {
          if (runL >= 5) score += 3 + (runL - 5);
          runC = mat[r][c];
          runL = 1;
        }
      }
      if (runL >= 5) score += 3 + (runL - 5);
    }
    for (var c = 0; c < n; c++) {
      var runC = mat[0][c], runL = 1;
      for (var r = 1; r < n; r++) {
        if (mat[r][c] == runC) {
          runL++;
        } else {
          if (runL >= 5) score += 3 + (runL - 5);
          runC = mat[r][c];
          runL = 1;
        }
      }
      if (runL >= 5) score += 3 + (runL - 5);
    }
    for (var r = 0; r < n - 1; r++) {
      for (var c = 0; c < n - 1; c++) {
        final v = mat[r][c];
        if (v == mat[r][c + 1] &&
            v == mat[r + 1][c] &&
            v == mat[r + 1][c + 1]) {
          score += 3;
        }
      }
    }
    var dark = 0;
    for (final row in mat) {
      for (final v in row) {
        dark += v;
      }
    }
    final k = ((dark * 100 ~/ (n * n)) - 50).abs() ~/ 5;
    return score + k * 10;
  }

  factory QrCodeMatrix.encode(String text) {
    final (version, codewords) = _encodeData(utf8.encode(text));
    final size = 17 + 4 * version;
    final mat = List.generate(size, (_) => List<int>.filled(size, 0));
    final func = List.generate(size, (_) => List<bool>.filled(size, false));

    void setFunc(int r, int c, int val) {
      if (r >= 0 && r < size && c >= 0 && c < size) {
        mat[r][c] = val;
        func[r][c] = true;
      }
    }

    for (final (fr, fc) in [(0, 0), (0, size - 7), (size - 7, 0)]) {
      for (var dr = -1; dr <= 7; dr++) {
        for (var dc = -1; dc <= 7; dc++) {
          final r = fr + dr, c = fc + dc;
          if (r >= 0 && r < size && c >= 0 && c < size) {
            final inOuter = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
            final isDark =
                inOuter &&
                (dr == 0 ||
                    dr == 6 ||
                    dc == 0 ||
                    dc == 6 ||
                    (dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4));
            setFunc(r, c, isDark ? 1 : 0);
          }
        }
      }
    }

    final centers = _specsM[version]!.$4;
    for (final ar in centers) {
      for (final ac in centers) {
        if (func[ar][ac]) continue;
        for (var dr = -2; dr <= 2; dr++) {
          for (var dc = -2; dc <= 2; dc++) {
            final d = math.max(dr.abs(), dc.abs());
            setFunc(ar + dr, ac + dc, (d == 0 || d == 2) ? 1 : 0);
          }
        }
      }
    }

    for (var i = 8; i < size - 8; i++) {
      final val = i % 2 == 0 ? 1 : 0;
      setFunc(6, i, val);
      setFunc(i, 6, val);
    }

    setFunc(4 * version + 9, 8, 1);
    for (var i = 0; i < 9; i++) {
      if (!func[8][i]) setFunc(8, i, 0);
      if (!func[i][8]) setFunc(i, 8, 0);
    }
    for (var i = 0; i < 8; i++) {
      setFunc(8, size - 1 - i, 0);
      if (i < 7) setFunc(size - 1 - i, 8, 0);
    }

    final bitStream = <int>[];
    for (final cw in codewords) {
      for (var s = 7; s >= 0; s--) {
        bitStream.add((cw >> s) & 1);
      }
    }

    var bIdx = 0;
    var col = size - 1;
    var upward = true;
    while (col > 0) {
      if (col == 6) col--;
      for (var step = 0; step < size; step++) {
        final r = upward ? (size - 1 - step) : step;
        for (final dc in const [0, -1]) {
          final c = col + dc;
          if (!func[r][c]) {
            mat[r][c] = bIdx < bitStream.length ? bitStream[bIdx] : 0;
            bIdx++;
          }
        }
      }
      upward = !upward;
      col -= 2;
    }

    var bestMat = mat;
    var bestScore = 1 << 30;
    for (var mask = 0; mask < 8; mask++) {
      final cand = [for (final row in mat) List<int>.from(row)];
      for (var r = 0; r < size; r++) {
        for (var c = 0; c < size; c++) {
          if (func[r][c]) continue;
          final invert = switch (mask) {
            0 => (r + c) % 2 == 0,
            1 => r % 2 == 0,
            2 => c % 3 == 0,
            3 => (r + c) % 3 == 0,
            4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
            5 => (r * c) % 2 + (r * c) % 3 == 0,
            6 => ((r * c) % 2 + (r * c) % 3) % 2 == 0,
            _ => ((r + c) % 2 + (r * c) % 3) % 2 == 0,
          };
          if (invert) cand[r][c] ^= 1;
        }
      }

      final fmt = _formatBitsM(mask);
      for (var i = 0; i < 15; i++) {
        final bit = (fmt >> i) & 1;
        if (i < 6) {
          cand[i][8] = bit;
        } else if (i < 8) {
          cand[i + 1][8] = bit;
        } else {
          cand[8][14 - i] = bit;
        }
        if (i < 8) {
          cand[8][size - 1 - i] = bit;
        } else {
          cand[size - 15 + i][8] = bit;
        }
      }

      final score = _penalty(cand);
      if (score < bestScore) {
        bestScore = score;
        bestMat = cand;
      }
    }

    return QrCodeMatrix._(bestMat);
  }
}

/// Renders a crisp scannable QR code widget for any plant QR string.
class QrCodeWidget extends StatelessWidget {
  const QrCodeWidget({
    super.key,
    required this.data,
    this.size = 156,
    this.foregroundColor = Colors.black,
    this.backgroundColor = Colors.white,
  });

  final String data;
  final double size;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final matrix = QrCodeMatrix.encode(data);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE5D8)),
      ),
      child: CustomPaint(
        painter: _QrPainter(matrix: matrix, color: foregroundColor),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter({required this.matrix, required this.color});

  final QrCodeMatrix matrix;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = matrix.size;
    final moduleSize = size.width / n;
    final paint = Paint()..color = color;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (matrix.modules[r][c] == 1) {
          canvas.drawRect(
            Rect.fromLTWH(
              c * moduleSize,
              r * moduleSize,
              moduleSize + 0.25,
              moduleSize + 0.25,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.matrix.modules != matrix.modules || oldDelegate.color != color;
}

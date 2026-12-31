import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../dsp/fft.dart';
import 'attack_locator.dart';
import 'onset_model_weights.g.dart';

/// Where guitar notes begin, found by a small convolutional network over band
/// energies. The fixed-rule [OnsetDetector] misses slurred and legato notes on
/// real playing; this one was trained to hear them.
///
/// Trained on GuitarSet (CC BY 4.0, attribution in the app's NOTICE) with
/// `tool/onset_model/train.py`, which also states the data split. The numbers
/// below (frame, hop, bands, layer shapes, peak picking) must match that file.
///
/// Trained on guitar notes only: not for claps, taps or voice.
final class NeuralOnsetDetector {
  const NeuralOnsetDetector();

  static const double _frameS = 0.046, _hopS = 0.010;
  static const double _lowHz = 50, _highHz = 8000, _scale = 100;
  static const int _bands = 48;

  /// A note cut off or damped is spectral change too. A candidate after which
  /// the level falls this far is that, not a beginning. Far below what a
  /// quieter note inside a ringing one does.
  static const double _minRiseDb = -30;

  static final _Model _model = _Model.decode(_fromHex(kOnsetModelHex.join()));

  /// Lower-case hex to bytes. By code unit: every new isolate decodes the
  /// model, and a substring per byte cost seconds there.
  static Uint8List _fromHex(String text) {
    int nibble(int c) => c <= 0x39 ? c - 0x30 : c - 0x57;
    final out = Uint8List(text.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = nibble(text.codeUnitAt(2 * i)) << 4 |
          nibble(text.codeUnitAt(2 * i + 1));
    }
    return out;
  }

  /// Sample indices of the note beginnings in [samples], in time order.
  List<int> attacks(List<double> samples, int sampleRate) {
    final hop = (_hopS * sampleRate).round();
    // No frame grid at such a rate: a fault of the caller, as for
    // [OnsetDetector].
    if (hop <= 0) throw ArgumentError.value(sampleRate, 'sampleRate');
    final probability = probabilities(samples, sampleRate);
    final found = <int>[];
    var last = -3;
    for (var i = 0; i < probability.length; i++) {
      final p = probability[i];
      // Also false for NaN, so broken audio gives no beginnings.
      if (!(p > _model.threshold) || i - last < 3) continue;
      var peak = true;
      for (var j = math.max(0, i - 1);
          j < math.min(probability.length, i + 2);
          j++) {
        if (probability[j] > p) peak = false;
      }
      if (!peak) continue;
      last = i;
      // The last frames are centred past the end of the buffer.
      final index = i * hop;
      if (index < samples.length &&
          AttackLocator.levelRiseDb(samples, sampleRate, index) >= _minRiseDb) {
        found.add(index);
      }
    }
    return found;
  }

  /// One value in 0..1 per 10 ms frame; frame `i` is centred on sample `i*hop`.
  Float64List probabilities(List<double> samples, int sampleRate) {
    if (samples.isEmpty) return Float64List(0);
    final energy = _bandEnergies(samples, sampleRate);
    return _model.run(energy, energy.length ~/ _bands);
  }

  /// `frames x bands` energies of triangular, log-spaced bands.
  Float64List _bandEnergies(List<double> x, int rate) {
    final size = (_frameS * rate).round();
    final hop = (_hopS * rate).round();
    final half = size ~/ 2;
    final frames = (x.length + half) ~/ hop + 1;
    final bins = math.min(size ~/ 2 + 1, (_highHz * size / rate).ceil() + 1);

    final edges = [
      for (var i = 0; i < _bands + 2; i++)
        _lowHz * math.pow(_highHz / _lowHz, i / (_bands + 1)),
    ];
    final from = List<int>.filled(_bands, 0);
    final weights = <Float64List>[];
    for (var b = 0; b < _bands; b++) {
      final lo = edges[b], mid = edges[b + 1], hi = edges[b + 2];
      var first = -1;
      final w = <double>[];
      for (var k = 0; k < bins; k++) {
        final hz = k * rate / size;
        final v = math.min((hz - lo) / (mid - lo), (hi - hz) / (hi - mid));
        if (v > 0) {
          if (first < 0) first = k;
          w.add(v);
        }
      }
      if (first < 0) {
        first = math.min(bins - 1, (mid * size / rate).round());
        w.add(1);
      }
      from[b] = first;
      weights.add(Float64List.fromList(w));
    }

    final window = Float64List(size);
    for (var n = 0; n < size; n++) {
      window[n] = 0.5 - 0.5 * math.cos(2 * math.pi * n / (size - 1));
    }
    final plan = DftPlan(size);
    final frame = Float64List(size);
    final magnitude = Float64List(bins);
    final out = Float64List(frames * _bands);
    for (var f = 0; f < frames; f++) {
      final start = f * hop - half;
      for (var n = 0; n < size; n++) {
        final i = start + n;
        frame[n] = i < 0 || i >= x.length ? 0 : x[i] * window[n];
      }
      final spectrum = plan.transformReal(frame, bins: bins);
      for (var k = 0; k < bins; k++) {
        magnitude[k] = math.sqrt(
            spectrum.re[k] * spectrum.re[k] + spectrum.im[k] * spectrum.im[k]);
      }
      for (var b = 0; b < _bands; b++) {
        final w = weights[b];
        var sum = 0.0;
        for (var k = 0; k < w.length; k++) {
          sum += w[k] * magnitude[from[b] + k];
        }
        out[f * _bands + b] = math.log(1 + _scale * sum / (size / 4));
      }
    }
    return out;
  }
}

/// Weights and forward pass. Layout of the bytes: `ONS3`, the threshold as
/// float32, then w1 b1 w2 b2 w3 b3 w5 b5 w4 b4 as float16, all little-endian
/// (`write_dart.py`). Half precision keeps the model small in the app.
final class _Model {
  _Model(this.threshold, this.w1, this.b1, this.w2, this.b2, this.w3, this.b3,
      this.w5, this.b5, this.w4, this.b4);

  factory _Model.decode(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    if (ascii.decode(bytes.sublist(0, 4)) != 'ONS3') {
      throw StateError('not an onset model');
    }
    var at = 8;
    Float64List take(int count) {
      final out = Float64List(count);
      for (var i = 0; i < count; i++) {
        out[i] = _half(data.getUint16(at, Endian.little));
        at += 2;
      }
      return out;
    }

    final model = _Model(
      data.getFloat32(4, Endian.little),
      take(_c1 * 2 * 3 * 7),
      take(_c1),
      take(_c2 * _c1 * 3 * 3),
      take(_c2),
      take(_hidden * _c2 * 5),
      take(_hidden),
      take(_hidden * _hidden * 3),
      take(_hidden),
      take(_hidden),
      take(1),
    );
    if (at != bytes.length) throw StateError('onset model has the wrong size');
    return model;
  }

  /// Channels of the two convolutions and width of the dense layer.
  static const int _c1 = 24, _c2 = 48, _hidden = 96;

  static double _half(int bits) {
    final sign = bits & 0x8000 == 0 ? 1.0 : -1.0;
    final exponent = (bits >> 10) & 0x1f;
    final fraction = bits & 0x3ff;
    if (exponent == 0) return sign * fraction * 5.960464477539063e-8; // 2^-24
    if (exponent == 31) throw StateError('onset model holds no number');
    return sign * (1024 + fraction) * math.pow(2.0, exponent - 25);
  }

  final double threshold;
  final Float64List w1, b1, w2, b2, w3, b3, w5, b5, w4, b4;

  Float64List run(Float64List energy, int frames) {
    const bands = 48;
    // Two input planes: the level and its rise since the frame before.
    final input = Float64List(2 * frames * bands);
    input.setRange(0, frames * bands, energy);
    for (var i = bands; i < frames * bands; i++) {
      input[frames * bands + i] = math.max(0, energy[i] - energy[i - bands]);
    }
    final first = _convPool(input, 2, frames, bands, w1, b1, _c1, 7, 1);
    final second =
        _convPool(first, _c1, frames, bands ~/ 3, w2, b2, _c2, 3, 2);

    const width = bands ~/ 9; // 5
    const features = _c2 * width;
    final hidden = Float64List(frames * _hidden);
    final x = Float64List(features);
    for (var t = 0; t < frames; t++) {
      for (var c = 0; c < _c2; c++) {
        for (var f = 0; f < width; f++) {
          x[c * width + f] = second[(c * frames + t) * width + f];
        }
      }
      for (var h = 0; h < _hidden; h++) {
        var sum = b3[h];
        for (var i = 0; i < features; i++) {
          sum += w3[h * features + i] * x[i];
        }
        hidden[t * _hidden + h] = math.max(0, sum);
      }
    }
    // The last layer adds what stands 4 frames back and ahead.
    final out = Float64List(frames);
    for (var t = 0; t < frames; t++) {
      var z = b4[0];
      for (var o = 0; o < _hidden; o++) {
        var sum = b5[o];
        for (var dt = 0; dt < 3; dt++) {
          final source = t + (dt - 1) * 4;
          if (source < 0 || source >= frames) continue;
          for (var i = 0; i < _hidden; i++) {
            sum += w5[(o * _hidden + i) * 3 + dt] * hidden[source * _hidden + i];
          }
        }
        z += w4[o] * (hidden[t * _hidden + o] + math.max(0, sum));
      }
      out[t] = 1 / (1 + math.exp(-z));
    }
    return out;
  }

  /// Convolution (3 frames by [kf] bands, zero padded to the same size, frames
  /// [dilation] apart), ReLU, then the maximum of every 3 neighbouring bands.
  /// Arrays are `channels x frames x bands`.
  static Float64List _convPool(
      Float64List input,
      int inChannels,
      int frames,
      int bands,
      Float64List w,
      Float64List bias,
      int outChannels,
      int kf,
      int dilation) {
    final pooled = bands ~/ 3;
    final out = Float64List(outChannels * frames * pooled);
    final row = Float64List(bands);
    final pad = kf ~/ 2;
    for (var o = 0; o < outChannels; o++) {
      for (var t = 0; t < frames; t++) {
        row.fillRange(0, bands, bias[o]);
        for (var i = 0; i < inChannels; i++) {
          for (var dt = 0; dt < 3; dt++) {
            final source = t + (dt - 1) * dilation;
            if (source < 0 || source >= frames) continue;
            final base = (i * frames + source) * bands;
            final kernel = ((o * inChannels + i) * 3 + dt) * kf;
            for (var j = 0; j < kf; j++) {
              final weight = w[kernel + j];
              final shift = j - pad;
              final end = math.min(bands, bands - shift);
              for (var f = math.max(0, -shift); f < end; f++) {
                row[f] += weight * input[base + f + shift];
              }
            }
          }
        }
        final base = (o * frames + t) * pooled;
        for (var p = 0; p < pooled; p++) {
          out[base + p] = math.max(0,
              math.max(row[3 * p], math.max(row[3 * p + 1], row[3 * p + 2])));
        }
      }
    }
    return out;
  }
}

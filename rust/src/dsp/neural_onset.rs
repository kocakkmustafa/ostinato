//! Port of `onset/neural_onset_detector.dart`: where guitar notes begin, by a small
//! convolutional network over band energies. Same order of operations as the Dart code.
//! The weights (`rust/models/onset_model.bin`) are written by `tool/onset_model/write_dart.py`
//! from the same file as the Dart constant.

use std::f64::consts::PI;

use super::attack_locator::AttackLocator;
use super::fft::{DftPlan, DspError};

const MODEL: &[u8] = include_bytes!("../../models/onset_model.bin");

const FRAME_S: f64 = 0.046;
const HOP_S: f64 = 0.010;
const LOW_HZ: f64 = 50.0;
const HIGH_HZ: f64 = 8000.0;
const SCALE: f64 = 100.0;
const BANDS: usize = 48;
const MIN_RISE_DB: f64 = -30.0;
/// Bands left after two poolings by three.
const WIDTH: usize = 5;
const FEATURES: usize = 32 * WIDTH;
const HIDDEN: usize = 64;

struct Model {
    threshold: f64,
    w1: Vec<f64>,
    b1: Vec<f64>,
    w2: Vec<f64>,
    b2: Vec<f64>,
    w3: Vec<f64>,
    b3: Vec<f64>,
    w5: Vec<f64>,
    b5: Vec<f64>,
    w4: Vec<f64>,
    b4: f64,
}

impl Model {
    /// `ONS2`, the threshold, then the arrays as little-endian `f32`.
    fn decode() -> Option<Self> {
        let body = MODEL.strip_prefix(b"ONS2")?;
        let (words, _) = body.as_chunks::<4>();
        let mut values = words.iter().map(|w| f64::from(f32::from_le_bytes(*w)));
        let threshold = values.next()?;
        let mut take = |count: usize| {
            let out: Vec<f64> = values.by_ref().take(count).collect();
            (out.len() == count).then_some(out)
        };
        Some(Self {
            threshold,
            w1: take(16 * 2 * 3 * 7)?,
            b1: take(16)?,
            w2: take(32 * 16 * 3 * 3)?,
            b2: take(32)?,
            w3: take(HIDDEN * FEATURES)?,
            b3: take(HIDDEN)?,
            w5: take(HIDDEN * HIDDEN * 3)?,
            b5: take(HIDDEN)?,
            w4: take(HIDDEN)?,
            b4: take(1)?.first().copied()?,
        })
    }
}

/// Sample indices of the note beginnings in `samples`, in time order.
///
/// # Errors
/// A sample rate without a frame grid, and the errors of the transform (a frame
/// too long for a plan). An empty buffer gives no beginnings.
pub fn neural_attacks(samples: &[f64], sample_rate: i64) -> Result<Vec<i64>, DspError> {
    let rate = sample_rate as f64;
    let hop = (HOP_S * rate).round() as i64;
    if hop <= 0 {
        return Err(DspError::BadSampleRate);
    }
    if samples.is_empty() {
        return Ok(Vec::new());
    }
    // The weights are part of the source; a test decodes them.
    let Some(model) = Model::decode() else {
        return Err(DspError::BadConfig);
    };
    let energy = band_energies(samples, sample_rate)?;
    // The network gives the logit of the Dart probability. Comparing logits is
    // the same decision and needs no `exp`, which the library does not import.
    let logit = model.run(&energy);
    let cut = (model.threshold / (1.0 - model.threshold)).ln();

    let mut found = Vec::new();
    let mut last = -3_i64;
    for (i, &p) in logit.iter().enumerate() {
        let at = i as i64;
        // Also false for NaN, so broken audio gives no beginnings.
        let loud = p > cut;
        if !loud || at - last < 3 {
            continue;
        }
        let around = logit.iter().skip(i.saturating_sub(2));
        if around.take(i.min(2) + 3).any(|&other| other > p) {
            continue;
        }
        last = at;
        let index = at * hop;
        if index < samples.len() as i64
            && AttackLocator::level_rise_db(samples, sample_rate, index) >= MIN_RISE_DB
        {
            found.push(index);
        }
    }
    Ok(found)
}

/// `frames x BANDS` energies of triangular, log-spaced bands.
fn band_energies(x: &[f64], sample_rate: i64) -> Result<Vec<f64>, DspError> {
    let rate = sample_rate as f64;
    let size = (FRAME_S * rate).round() as usize;
    let hop = (HOP_S * rate).round() as usize;
    let half = size / 2;
    let frames = (x.len() + half) / hop + 1;
    let bins = (size / 2 + 1).min((HIGH_HZ * size as f64 / rate).ceil() as usize + 1);

    let edges: Vec<f64> = (0..BANDS + 2)
        .map(|i| LOW_HZ * (HIGH_HZ / LOW_HZ).powf(i as f64 / (BANDS + 1) as f64))
        .collect();
    let bands: Vec<(usize, Vec<f64>)> = edges
        .windows(3)
        .map(|edge| {
            let (lo, mid, hi) = match *edge {
                [lo, mid, hi] => (lo, mid, hi),
                _ => (0.0, 0.0, 0.0),
            };
            let mut first = None;
            let mut weights = Vec::new();
            for k in 0..bins {
                let hz = k as f64 * rate / size as f64;
                let v = ((hz - lo) / (mid - lo)).min((hi - hz) / (hi - mid));
                if v > 0.0 {
                    first.get_or_insert(k);
                    weights.push(v);
                }
            }
            match first {
                Some(first) => (first, weights),
                None => {
                    let nearest = (mid * size as f64 / rate).round() as usize;
                    (nearest.min(bins.saturating_sub(1)), vec![1.0])
                }
            }
        })
        .collect();

    let window: Vec<f64> = (0..size)
        .map(|n| 0.5 - 0.5 * (2.0 * PI * n as f64 / (size as f64 - 1.0)).cos())
        .collect();
    let plan = DftPlan::new(size)?;
    let mut frame = vec![0.0_f64; size];
    let mut out = Vec::with_capacity(frames * BANDS);
    for f in 0..frames {
        let start = (f * hop) as i64 - half as i64;
        for ((n, slot), w) in frame.iter_mut().enumerate().zip(&window) {
            let i = start + n as i64;
            let v = usize::try_from(i).ok().and_then(|i| x.get(i));
            *slot = v.map_or(0.0, |v| v * w);
        }
        let (re, im) = plan.transform_real(&frame, Some(bins))?;
        let magnitude: Vec<f64> = re
            .iter()
            .zip(&im)
            .map(|(r, i)| (r * r + i * i).sqrt())
            .collect();
        for (from, weights) in &bands {
            let sum = weights
                .iter()
                .zip(magnitude.iter().skip(*from))
                .fold(0.0, |sum, (w, m)| sum + w * m);
            out.push((1.0 + SCALE * sum / (size as f64 / 4.0)).ln());
        }
    }
    Ok(out)
}

impl Model {
    /// One logit per frame.
    fn run(&self, energy: &[f64]) -> Vec<f64> {
        let frames = energy.len() / BANDS;
        // Two input planes: the level and its rise since the frame before.
        let mut input = energy.to_vec();
        input.extend(energy.iter().take(BANDS).map(|_| 0.0));
        input.extend(
            energy
                .iter()
                .skip(BANDS)
                .zip(energy)
                .map(|(now, before)| (now - before).max(0.0)),
        );
        let first = conv_pool(&input, frames, BANDS, &self.w1, &self.b1, 2, 7, 1);
        let second = conv_pool(&first, frames, BANDS / 3, &self.w2, &self.b2, 16, 3, 2);

        // `second` is channels x frames x WIDTH; the dense layer reads one frame.
        let mut hidden = Vec::with_capacity(frames * HIDDEN);
        let mut features = Vec::with_capacity(FEATURES);
        for t in 0..frames {
            features.clear();
            for channel in second.chunks_exact(frames * WIDTH) {
                features.extend(channel.iter().skip(t * WIDTH).take(WIDTH));
            }
            for (row, bias) in self.w3.as_chunks::<FEATURES>().0.iter().zip(&self.b3) {
                let sum = row
                    .iter()
                    .zip(&features)
                    .fold(*bias, |sum, (w, v)| sum + w * v);
                hidden.push(sum.max(0.0));
            }
        }

        // The last layer adds what stands 4 frames back and ahead.
        (0..frames)
            .map(|t| {
                let own = hidden.iter().skip(t * HIDDEN).take(HIDDEN);
                let rows = self.w5.as_chunks::<{ HIDDEN * 3 }>().0.iter();
                let mut z = self.b4;
                for (((row, bias), out), own) in rows.zip(&self.b5).zip(&self.w4).zip(own) {
                    let mut sum = *bias;
                    for dt in 0..3 {
                        let Some(source) = (t + dt * 4).checked_sub(4).filter(|s| *s < frames)
                        else {
                            continue;
                        };
                        let weights = row.iter().skip(dt).step_by(3);
                        for (w, v) in weights.zip(hidden.iter().skip(source * HIDDEN)) {
                            sum += w * v;
                        }
                    }
                    z += out * (own + sum.max(0.0));
                }
                z
            })
            .collect()
    }
}

/// Convolution (3 frames by `kf` bands, zero padded to the same size, frames
/// `dilation` apart), ReLU, then the maximum of every 3 neighbouring bands.
/// Arrays are `channels x frames x bands`.
#[allow(clippy::too_many_arguments)]
fn conv_pool(
    input: &[f64],
    frames: usize,
    bands: usize,
    w: &[f64],
    bias: &[f64],
    in_channels: usize,
    kf: usize,
    dilation: usize,
) -> Vec<f64> {
    let pad = kf / 2;
    let mut out = Vec::with_capacity(bias.len() * frames * (bands / 3));
    let mut row = vec![0.0_f64; bands];
    // One output channel: `in_channels x 3 x kf` weights.
    for (kernels, &b) in w.chunks_exact(in_channels * 3 * kf).zip(bias) {
        for t in 0..frames {
            row.fill(b);
            for (channel, per_channel) in kernels.chunks_exact(3 * kf).enumerate() {
                for (dt, kernel) in per_channel.chunks_exact(kf).enumerate() {
                    let Some(source) = (t + dt * dilation)
                        .checked_sub(dilation)
                        .filter(|s| *s < frames)
                    else {
                        continue;
                    };
                    let base = (channel * frames + source) * bands;
                    let Some(line) = input.get(base..base + bands) else {
                        continue;
                    };
                    for (j, &weight) in kernel.iter().enumerate() {
                        let targets = row.iter_mut().skip(pad.saturating_sub(j));
                        let values = line.iter().skip(j.saturating_sub(pad));
                        for (slot, v) in targets.zip(values) {
                            *slot += weight * v;
                        }
                    }
                }
            }
            out.extend(
                row.as_chunks::<3>()
                    .0
                    .iter()
                    .map(|three| three.iter().fold(0.0_f64, |most, &v| most.max(v))),
            );
        }
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn the_weights_decode() {
        assert!(super::Model::decode().is_some());
    }
}

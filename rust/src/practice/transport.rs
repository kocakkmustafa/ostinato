//! `practice_transport.dart`: `PracticeTransport`, `ReachedEvent`,
//! `TransportStep` (`PracticeTempo` ayrı: `tempo.rs`).

use super::score::{PracticeEvent, PracticeScore};

/// Dart `ArgumentError('Loop outside the score')` karşılığı.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TransportError;

#[derive(Clone, Debug, PartialEq)]
pub struct ReachedEvent {
    pub event: PracticeEvent,
    pub pass: i64,
    /// Bu notanın beklendiği metronom vuruşu (yakalama saati ızgarası).
    pub metronome_beat: f64,
}

#[derive(Clone, Debug, PartialEq)]
pub struct TransportStep {
    /// NOW çizgisinin altındaki ders vuruşu.
    pub display_beat: f64,
    pub reached: Vec<ReachedEvent>,
    pub finished: bool,
}

#[derive(Clone, Debug)]
pub struct PracticeTransport {
    pub score: PracticeScore,
    pub count_in_beats: i64,
    pub loop_range: Option<(f64, f64)>,
    pub wait_mode: bool,
    pub resume_at_beat: Option<f64>,
    pub start_pass: i64,
    shift: f64,
    started: bool,
    floor: f64,
    pass: i64,
    next_event: usize,
    held: Option<usize>,
    held_pass: Option<i64>,
    held_metronome_beat: Option<f64>,
    finished: bool,
}

impl PracticeTransport {
    pub fn new(
        score: PracticeScore,
        count_in_beats: i64,
        loop_range: Option<(f64, f64)>,
        wait_mode: bool,
        resume_at_beat: Option<f64>,
        start_pass: i64,
    ) -> Result<PracticeTransport, TransportError> {
        if let Some((start, end)) = loop_range {
            if start < 0.0 || end > score.total_beats || end <= start {
                return Err(TransportError);
            }
        }
        Ok(PracticeTransport {
            score,
            count_in_beats,
            loop_range,
            wait_mode,
            resume_at_beat,
            start_pass,
            shift: 0.0,
            started: false,
            floor: f64::NEG_INFINITY,
            pass: start_pass,
            next_event: 0,
            held: None,
            held_pass: None,
            held_metronome_beat: None,
            finished: false,
        })
    }

    pub fn pass(&self) -> i64 {
        self.pass
    }

    pub fn finished(&self) -> bool {
        self.finished
    }

    pub fn held_event(&self) -> Option<usize> {
        self.held
    }

    /// Tutulan notaya ulaşılan metronom vuruşu.
    pub fn held_since_metronome_beat(&self) -> Option<f64> {
        self.held_metronome_beat
    }

    pub fn held_pass(&self) -> Option<i64> {
        self.held_pass
    }

    fn start_beat(&self) -> f64 {
        self.loop_range.map_or(0.0, |l| l.0)
    }

    fn end_beat(&self) -> f64 {
        self.loop_range.map_or(self.score.total_beats, |l| l.1)
    }

    fn first_pass_beat(&self) -> f64 {
        self.resume_at_beat.unwrap_or_else(|| self.start_beat())
    }

    fn event_start(&self, index: usize) -> f64 {
        self.score.events.get(index).map_or(0.0, |e| e.start_beat)
    }

    /// Ders vuruşu [lesson_beat]'in şimdi çaldığı metronom vuruşu.
    pub fn metronome_beat_for(&self, lesson_beat: f64) -> f64 {
        self.count_in_beats as f64 + self.shift + lesson_beat
    }

    /// Metronom vuruşu [m]'ye ilerler; gösterim vuruşunu ve başlangıcı
    /// geçilen her notayı döndürür (her döngü turu notaları yeniden bildirir).
    pub fn advance(&mut self, m: f64) -> TransportStep {
        let mut reached: Vec<ReachedEvent> = Vec::new();
        if self.finished {
            return TransportStep {
                display_beat: self.end_beat(),
                reached,
                finished: true,
            };
        }
        if !self.started {
            self.started = true;
            self.shift = -self.first_pass_beat();
            self.next_event = self.first_index_at_or_after(self.first_pass_beat());
        }
        if let Some(h) = self.held {
            return TransportStep {
                display_beat: self.event_start(h),
                reached,
                finished: false,
            };
        }
        let count_in = self.count_in_beats as f64;
        let mut lesson = m - count_in - self.shift;
        let mut guard = 0;
        while guard < 1000 {
            guard += 1;
            // (son, lesson] aralığında başlayan notaları bildir.
            while let Some(e) = self.score.events.get(self.next_event) {
                if e.start_beat >= self.end_beat() || e.start_beat > lesson {
                    break;
                }
                if e.start_beat >= self.start_beat() {
                    let event = e.clone();
                    let start = event.start_beat;
                    reached.push(ReachedEvent {
                        event,
                        pass: self.pass,
                        metronome_beat: self.metronome_beat_for(start),
                    });
                    if self.wait_mode {
                        self.held = Some(self.next_event);
                        self.held_pass = Some(self.pass);
                        self.held_metronome_beat = Some(m);
                        self.next_event += 1;
                        return TransportStep {
                            display_beat: start,
                            reached,
                            finished: false,
                        };
                    }
                }
                self.next_event += 1;
            }
            if lesson < self.end_beat() {
                break;
            }
            if self.loop_range.is_none() {
                self.finished = true;
                return TransportStep {
                    display_beat: self.end_beat(),
                    reached,
                    finished: true,
                };
            }
            // Döngüyü sar.
            self.shift += self.end_beat() - self.start_beat();
            self.pass += 1;
            self.floor = f64::NEG_INFINITY;
            self.next_event = self.first_index_at_or_after(self.start_beat());
            lesson = m - count_in - self.shift;
        }
        TransportStep {
            display_beat: lesson.max(self.floor),
            reached,
            finished: false,
        }
    }

    /// Tutulan notayı metronom vuruşu [m]'de bırakır: sonraki nota yazılı
    /// aralığını korur ve daha sonraki bir tıkta düşer.
    pub fn release_held(&mut self, m: f64) {
        let Some(held) = self.held else {
            return;
        };
        let s = self.event_start(held);
        let needed = (m - self.count_in_beats as f64 - s).ceil();
        self.shift = self.shift.max(needed);
        self.floor = s;
        self.held = None;
        self.held_pass = None;
        self.held_metronome_beat = None;
    }

    fn first_index_at_or_after(&self, beat: f64) -> usize {
        self.score
            .events
            .iter()
            .position(|e| e.start_beat >= beat)
            .unwrap_or(self.score.events.len())
    }
}

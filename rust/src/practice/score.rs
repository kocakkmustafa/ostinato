//! `practice_score.dart`: `practice.sequence` ayrıştırma ve gitar yardımcıları.
//!
//! Dart düzenli ifadeleri (`RegExp`) elle yazılmış eşleyicilerdir (yeni
//! bağımlılık yok); her biri Dart ifadesinin yazılışını yorumunda taşır.
//! Boşluk kümeleri Dart'ınkilerdir (`trim` ve JS `\s`).

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EventKind {
    Pitch,
    Onset,
    Degree,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PracticeEvent {
    pub index: usize,
    pub kind: EventKind,
    /// Dersin başından çeyrek vuruş.
    pub start_beat: f64,
    pub duration_beats: f64,
    pub bar: i64,
    pub midi: Option<i64>,
    /// Derste yazıldığı gibi (`E2`).
    pub pitch_name: Option<String>,
    pub degree: Option<i64>,
    /// Derece üstündeki değiştirme işareti (yarım ses): `b3` → -1.
    pub degree_shift: i64,
    /// Derece üstündeki oktav işareti: `5'` → +1, `5,` → -1.
    pub degree_octave: i64,
}

/// Dart `FormatException` karşılığı.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ScoreError(pub String);

pub(super) fn err<T>(msg: &str) -> Result<T, ScoreError> {
    Err(ScoreError(msg.to_string()))
}

#[derive(Clone, Debug, PartialEq)]
pub struct PracticeScore {
    pub events: Vec<PracticeEvent>,
    /// Ölçü başına çeyrek vuruş (`3/4` → 3, `6/8` → 3).
    pub beats_per_bar: i64,
    pub total_beats: f64,
}

struct Raw {
    kind: EventKind,
    start: f64,
    duration: f64,
    midi: Option<i64>,
    name: Option<String>,
    degree: Option<i64>,
    degree_shift: i64,
    degree_octave: i64,
}

impl Raw {
    fn plain(kind: EventKind, start: f64, duration: f64) -> Raw {
        Raw {
            kind,
            start,
            duration,
            midi: None,
            name: None,
            degree: None,
            degree_shift: 0,
            degree_octave: 0,
        }
    }
}

/// Dart `String.trim` boşlukları.
pub(super) fn is_trim_ws(c: char) -> bool {
    c == '\u{85}' || is_js_ws(c)
}

/// Dart `RegExp` `\s` (JS kümesi).
pub(crate) fn is_js_ws(c: char) -> bool {
    const SPACES: [char; 11] = [
        ' ', '\u{a0}', '\u{1680}', '\u{2028}', '\u{2029}', '\u{202f}', '\u{205f}', '\u{3000}',
        '\u{feff}', '\u{b}', '\u{c}',
    ];
    matches!(c, '\t' | '\n' | '\r' | '\u{2000}'..='\u{200a}') || SPACES.contains(&c)
}

fn is_acc(c: char) -> bool {
    matches!(c, '#' | 'b' | '♯' | '♭')
}

fn is_letter(c: char) -> bool {
    matches!(c, 'A'..='G')
}

fn is_dur_char(c: char) -> bool {
    matches!(c, 'w' | 'h' | 'q' | 'e' | 't' | 's')
}

/// `^\s*(\d{1,2})/(\d{1,2})\s*:\s*` → (üst, alt, bayt sonu).
fn parse_meter(text: &str) -> Option<(i64, i64, usize)> {
    let cs: Vec<(usize, char)> = text.char_indices().collect();
    let at = |i: usize| cs.get(i).map(|p| p.1);
    let end_of = |i: usize| cs.get(i).map_or(text.len(), |p| p.0);
    let mut i = 0;
    while at(i).is_some_and(is_js_ws) {
        i += 1;
    }
    let digits = |i: &mut usize| -> Option<i64> {
        let start = *i;
        while *i - start < 2 && at(*i).is_some_and(|c| c.is_ascii_digit()) {
            *i += 1;
        }
        if *i == start {
            return None;
        }
        cs.get(start..*i)?
            .iter()
            .map(|p| p.1)
            .collect::<String>()
            .parse()
            .ok()
    };
    let top = digits(&mut i)?;
    if at(i)? != '/' {
        return None;
    }
    i += 1;
    let bottom = digits(&mut i)?;
    while at(i).is_some_and(is_js_ws) {
        i += 1;
    }
    if at(i)? != ':' {
        return None;
    }
    i += 1;
    while at(i).is_some_and(is_js_ws) {
        i += 1;
    }
    Some((top, bottom, end_of(i)))
}

/// `^[A-G][#b♯♭]?(?:m|maj7|m7|7|sus2|sus4|add9|dim|aug)?(?:/[A-G][#b♯♭]?)?$`
fn is_chord_label(t: &[char]) -> bool {
    const SUFFIXES: [&str; 10] = [
        "m", "maj7", "m7", "7", "sus2", "sus4", "add9", "dim", "aug", "",
    ];
    fn bass_ok(t: &[char], j: usize) -> bool {
        if j == t.len() {
            return true;
        }
        if t.get(j) == Some(&'/') && t.get(j + 1).is_some_and(|c| is_letter(*c)) {
            let k = j + 2;
            return k == t.len() || (t.get(k).is_some_and(|c| is_acc(*c)) && k + 1 == t.len());
        }
        false
    }
    let suffix_ok = |i: usize| {
        SUFFIXES.iter().any(|s| {
            let sc: Vec<char> = s.chars().collect();
            t.get(i..i + sc.len()) == Some(&sc[..]) && bass_ok(t, i + sc.len())
        })
    };
    if !t.first().is_some_and(|c| is_letter(*c)) {
        return false;
    }
    suffix_ok(1) || (t.get(1).is_some_and(|c| is_acc(*c)) && suffix_ok(2))
}

/// `^[A-G][#b♯♭]?5$`
fn is_power_chord(t: &[char]) -> bool {
    if !t.first().is_some_and(|c| is_letter(*c)) {
        return false;
    }
    match t.get(1..) {
        Some(['5']) => true,
        Some([a, '5']) => is_acc(*a),
        _ => false,
    }
}

/// `^[×x](\d{1,2})$` → sayı.
pub(super) fn repeat_count(t: &[char]) -> Option<i64> {
    let (first, digits) = t.split_first()?;
    if !matches!(first, '×' | 'x') || digits.is_empty() || digits.len() > 2 {
        return None;
    }
    if !digits.iter().all(char::is_ascii_digit) {
        return None;
    }
    digits.iter().collect::<String>().parse().ok()
}

/// `^([A-G])([#b♯♭]?)(-?\d)(?::([whqets~.r]+))?$`
pub(super) struct PitchToken {
    pub letter: char,
    pub accidental: Option<char>,
    pub octave: String,
    pub duration: Option<String>,
}

pub(super) fn match_pitch(t: &[char]) -> Option<PitchToken> {
    let letter = *t.first().filter(|c| is_letter(**c))?;
    let mut i = 1;
    let accidental = t.get(i).copied().filter(|c| is_acc(*c));
    if accidental.is_some() {
        i += 1;
    }
    let mut octave = String::new();
    if t.get(i) == Some(&'-') {
        octave.push('-');
        i += 1;
    }
    let d = *t.get(i).filter(|c| c.is_ascii_digit())?;
    octave.push(d);
    i += 1;
    if i == t.len() {
        return Some(PitchToken {
            letter,
            accidental,
            octave,
            duration: None,
        });
    }
    if t.get(i) != Some(&':') {
        return None;
    }
    let dur = t.get(i + 1..)?;
    if dur.is_empty()
        || !dur
            .iter()
            .all(|c| is_dur_char(*c) || matches!(c, '~' | '.' | 'r'))
    {
        return None;
    }
    Some(PitchToken {
        letter,
        accidental,
        octave,
        duration: Some(dur.iter().collect()),
    })
}

/// `^(?:[whqets]\.?)(?:~[whqets]\.?)*r?$`
pub(super) fn is_rhythm(t: &[char]) -> bool {
    if !t.first().is_some_and(|c| is_dur_char(*c)) {
        return false;
    }
    let mut i = 1;
    if t.get(i) == Some(&'.') {
        i += 1;
    }
    while t.get(i) == Some(&'~') {
        if !t.get(i + 1).is_some_and(|c| is_dur_char(*c)) {
            return false;
        }
        i += 2;
        if t.get(i) == Some(&'.') {
            i += 1;
        }
    }
    if t.get(i) == Some(&'r') {
        i += 1;
    }
    i == t.len()
}

fn is_rhythm_token(token: &str) -> bool {
    if token == "ee" {
        return true;
    }
    let body = token.strip_suffix('~').unwrap_or(token);
    is_rhythm(&body.chars().collect::<Vec<_>>())
}

/// `([b#♭♯]?)(\d+)([',]*)(?::([whqets~.]+))?` bir derece parçası.
struct DegreeItem {
    shift: i64,
    digits: String,
    octave: i64,
    duration: Option<String>,
}

/// `start`tan bir derece parçası eşler; (parça, bitiş indisi).
fn match_degree_item(t: &[char], start: usize) -> Option<(DegreeItem, usize)> {
    let mut i = start;
    let shift = match t.get(i) {
        Some('b' | '♭') => {
            i += 1;
            -1
        }
        Some('#' | '♯') => {
            i += 1;
            1
        }
        _ => 0,
    };
    let ds = i;
    while t.get(i).is_some_and(char::is_ascii_digit) {
        i += 1;
    }
    if i == ds {
        return None;
    }
    let digits: String = t.get(ds..i)?.iter().collect();
    let mut octave = 0;
    while let Some(c @ ('\'' | ',')) = t.get(i) {
        octave += if *c == '\'' { 1 } else { -1 };
        i += 1;
    }
    let mut duration = None;
    if t.get(i) == Some(&':') {
        let ds = i + 1;
        let mut j = ds;
        while t
            .get(j)
            .is_some_and(|c| is_dur_char(*c) || matches!(c, '~' | '.'))
        {
            j += 1;
        }
        if j == ds {
            return None;
        }
        duration = Some(t.get(ds..j)?.iter().collect());
        i = j;
    }
    Some((
        DegreeItem {
            shift,
            digits,
            octave,
            duration,
        },
        i,
    ))
}

/// `^item(?:-item)*$`
fn is_degrees(t: &[char]) -> bool {
    let Some((_, mut end)) = match_degree_item(t, 0) else {
        return false;
    };
    loop {
        if end == t.len() {
            return true;
        }
        if t.get(end) != Some(&'-') {
            return false;
        }
        match match_degree_item(t, end + 1) {
            Some((_, e)) => end = e,
            None => return false,
        }
    }
}

pub(super) fn duration(token: &str) -> Result<f64, ScoreError> {
    let mut total = 0.0;
    for part in token.split('~') {
        let cs: Vec<char> = part.chars().collect();
        let Some(first) = cs.first() else {
            return err("Bad tie");
        };
        let base = match first {
            'w' => 4.0,
            'h' => 2.0,
            'q' => 1.0,
            'e' => 0.5,
            // Üçlemeli sekizlik: bir vuruşta üç.
            't' => 1.0 / 3.0,
            's' => 0.25,
            _ => return err("Bad duration"),
        };
        if cs.len() == 1 {
            total += base;
        } else if cs.len() == 2 && cs.get(1) == Some(&'.') {
            total += base * 1.5;
        } else {
            return err("Bad duration");
        }
    }
    Ok(total)
}

pub(super) fn midi_of(
    letter: char,
    accidental: Option<char>,
    octave: &str,
) -> Result<i64, ScoreError> {
    let step = match letter {
        'C' => 0,
        'D' => 2,
        'E' => 4,
        'F' => 5,
        'G' => 7,
        'A' => 9,
        _ => 11,
    };
    let shift = match accidental {
        Some('#' | '♯') => 1,
        Some('b' | '♭') => -1,
        _ => 0,
    };
    let Ok(oct) = octave.parse::<i64>() else {
        return err("Bad octave");
    };
    let midi = (oct + 1) * 12 + step + shift;
    if !(0..=127).contains(&midi) {
        return err("Pitch out of range");
    }
    Ok(midi)
}

/// Satırın başındaki ölçü işareti: (ölçü başına çeyrek vuruş, kalan metin).
/// İşaret yoksa 4/4.
pub(super) fn split_meter(sequence: &str) -> Result<(i64, &str), ScoreError> {
    let text = sequence.trim_matches(is_trim_ws);
    if text.is_empty() {
        return err("Empty sequence");
    }
    let Some((top, bottom, end)) = parse_meter(text) else {
        return Ok((4, text));
    };
    if !(1..=12).contains(&top) || ![2, 4, 8].contains(&bottom) {
        return err("Unsupported meter");
    }
    if (top * 4) % bottom != 0 {
        return err("Meter must fill whole beats");
    }
    Ok((top * 4 / bottom, text.get(end..).unwrap_or("")))
}

impl PracticeScore {
    /// `powerChordLabels`: gitar satırları güç akorlarını `E5 ee ee` diye yazar;
    /// çıplak ritim jetonundan önceki `X5` etiket sayılır (perde değil).
    pub fn parse(sequence: &str, power_chord_labels: bool) -> Result<PracticeScore, ScoreError> {
        let (beats_per_bar, text) = split_meter(sequence)?;
        let bpb = beats_per_bar as f64;

        let mut raw: Vec<Raw> = Vec::new();
        let mut position = 0.0_f64;
        let mut repeats: i64 = 1;
        // `q~ | q`: bağlı nota tek vuruştur, ölçü çizgisini aşar.
        let mut tie_in = false;
        for segment in text.split('|') {
            let trimmed = segment.trim_matches(is_trim_ws);
            let tokens: Vec<&str> = trimmed.split(is_js_ws).filter(|t| !t.is_empty()).collect();
            if tokens.is_empty() {
                continue;
            }
            // Her bölüm bir ölçü çizgisinde başlar.
            position = (position / bpb).ceil() * bpb;
            for (ti, token) in tokens.iter().enumerate() {
                let tc: Vec<char> = token.chars().collect();
                if is_chord_label(&tc) {
                    continue;
                }
                if power_chord_labels
                    && is_power_chord(&tc)
                    && tokens.get(ti + 1).is_some_and(|n| is_rhythm_token(n))
                {
                    continue;
                }
                if let Some(n) = repeat_count(&tc) {
                    repeats = n;
                    if repeats < 1 {
                        return err("Bad repeat");
                    }
                    continue;
                }
                if let Some(p) = match_pitch(&tc) {
                    let dur = match &p.duration {
                        None => 1.0,
                        Some(d) => duration(d)?,
                    };
                    let name = token.split(':').next().unwrap_or("").to_string();
                    raw.push(Raw {
                        midi: Some(midi_of(p.letter, p.accidental, &p.octave)?),
                        name: Some(name),
                        ..Raw::plain(EventKind::Pitch, position, dur)
                    });
                    position += dur;
                    tie_in = false;
                    continue;
                }
                let stripped: Vec<char> =
                    token.strip_suffix('~').unwrap_or(token).chars().collect();
                tie_in = tie_in && is_rhythm(&stripped);
                if is_degrees(&tc) {
                    for d in token.split('-') {
                        let dc: Vec<char> = d.chars().collect();
                        let Some((item, _)) = match_degree_item(&dc, 0) else {
                            return err("Bad degree");
                        };
                        let dur = match &item.duration {
                            None => 1.0,
                            Some(x) => duration(x)?,
                        };
                        let Ok(degree) = item.digits.parse::<i64>() else {
                            return err("Bad degree number");
                        };
                        raw.push(Raw {
                            degree: Some(degree),
                            degree_shift: item.shift,
                            degree_octave: item.octave,
                            ..Raw::plain(EventKind::Degree, position, dur)
                        });
                        position += dur;
                    }
                    continue;
                }
                if *token == "ee" {
                    for _ in 0..2 {
                        raw.push(Raw::plain(EventKind::Onset, position, 0.5));
                        position += 0.5;
                    }
                    continue;
                }
                let tie_out = tc.len() > 1 && token.ends_with('~');
                let body: &str = if tie_out {
                    token.strip_suffix('~').unwrap_or(token)
                } else {
                    token
                };
                let bc: Vec<char> = body.chars().collect();
                if is_rhythm(&bc) {
                    let rest = body.ends_with('r');
                    let dur = duration(if rest {
                        body.strip_suffix('r').unwrap_or(body)
                    } else {
                        body
                    })?;
                    if rest {
                        // Es açık bağı bitirir.
                    } else if tie_in && !raw.is_empty() {
                        if let Some(last) = raw.pop() {
                            raw.push(Raw::plain(last.kind, last.start, last.duration + dur));
                        }
                    } else {
                        raw.push(Raw::plain(EventKind::Onset, position, dur));
                    }
                    position += dur;
                    tie_in = tie_out && !rest;
                    continue;
                }
                return err("Unknown sequence token");
            }
        }
        if raw.is_empty() {
            return err("No events");
        }
        let pass_beats = (position / bpb).ceil() * bpb;
        let mut events = Vec::with_capacity(raw.len() * repeats as usize);
        for r in 0..repeats {
            for e in &raw {
                let start = e.start + r as f64 * pass_beats;
                events.push(PracticeEvent {
                    index: events.len(),
                    kind: e.kind,
                    start_beat: start,
                    duration_beats: e.duration,
                    bar: (start / bpb).floor() as i64,
                    midi: e.midi,
                    pitch_name: e.name.clone(),
                    degree: e.degree,
                    degree_shift: e.degree_shift,
                    degree_octave: e.degree_octave,
                });
            }
        }
        Ok(PracticeScore {
            events,
            beats_per_bar,
            total_beats: pass_beats * repeats as f64,
        })
    }

    pub fn bar_count(&self) -> i64 {
        (self.total_beats / self.beats_per_bar as f64).ceil() as i64
    }

    pub fn has_pitches(&self) -> bool {
        self.events.iter().any(|e| e.kind == EventKind::Pitch)
    }

    /// Her olay bir ritim vuruşudur: satır yalnız vuruş zamanlamasıyla yargılanır (A3).
    pub fn is_rhythm_only(&self) -> bool {
        !self.events.is_empty() && self.events.iter().all(|e| e.kind == EventKind::Onset)
    }

    /// Başlangıcı `[from, to)` içinde olan olaylar.
    pub fn starting_in(&self, from: f64, to: f64) -> impl Iterator<Item = &PracticeEvent> {
        self.events
            .iter()
            .filter(move |e| e.start_beat >= from && e.start_beat < to)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GuitarTabPosition {
    pub string: i64,
    pub fret: i64,
}

/// Standart akort, sesli perde: 1. tel = E4 … 6. tel = E2.
pub const STANDARD_TUNING_MIDI: [i64; 6] = [64, 59, 55, 50, 45, 40];

fn rank(p: GuitarTabPosition) -> i64 {
    if p.fret <= 4 {
        p.fret
    } else {
        100 + p.fret
    }
}

/// İlk konum: perde 0–4 arasında en düşük perde kazanır (boş teller önce);
/// üstünde her yerde en düşük perde. Gitar çalamıyorsa `None`.
pub fn guitar_tab_position(midi: i64, tuning: &[i64], max_fret: i64) -> Option<GuitarTabPosition> {
    let mut best: Option<GuitarTabPosition> = None;
    for (s, open) in tuning.iter().enumerate() {
        let fret = midi - open;
        if fret < 0 || fret > max_fret {
            continue;
        }
        let candidate = GuitarTabPosition {
            string: s as i64 + 1,
            fret,
        };
        if best.is_none_or(|b| rank(candidate) < rank(b)) {
            best = Some(candidate);
        }
    }
    best
}

/// Diyezli bilimsel perde adı (`61` → `C#4`).
pub fn midi_name(midi: i64) -> String {
    const NAMES: [&str; 12] = [
        "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B",
    ];
    let name = NAMES
        .get(midi.rem_euclid(12) as usize)
        .copied()
        .unwrap_or("");
    format!("{name}{}", midi / 12 - 1)
}

/// `[first_bar, last_bar]` (dahil) ölçüleri vuruş aralığı olarak.
pub fn bar_range(score: &PracticeScore, first_bar: i64, last_bar: i64) -> (f64, f64) {
    let a = first_bar.max(0);
    let b = (score.bar_count() - 1).min(last_bar);
    let bpb = score.beats_per_bar as f64;
    (a as f64 * bpb, (b + 1) as f64 * bpb)
}

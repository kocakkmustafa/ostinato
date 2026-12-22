//! Dart'tan gelen ilerleme kaydının denetimi ve `sync` kaydına çevrilmesi
//! (O2-086). Kayıt ya bütün çevrilir ya da hata döner: hiçbir alan kırpılmaz,
//! tahmin edilmez ya da sessizce atılmaz.

use std::collections::BTreeMap;

use crate::api::{
    ProgressAttempt, ProgressCheck, ProgressDeviceRuns, ProgressError, ProgressErrorKind,
    ProgressLedger, ProgressPass, ProgressRecord, ProgressTestSection,
};
use crate::sync::{Attempt, Check, Entry, Ledger, Part, Pass, Payload};

/// Köprünün bildiği kayıt biçimi (Dart `progressFileFormat`). Biçim 1 satırı
/// önce Dart'ta çevrilir (`V1PracticeRecord.fromFormat1`).
const FORMAT: i64 = 2;

/// JSON adı → `sync::Check::evidence` kodu (dizideki yer). Sıra değişmez.
const EVIDENCE: [&str; 4] = ["self_report", "tuner_check", "drill_pass", "test_pass"];

/// Dart `DateTime`'ın taşıyabildiği en uzak an (ms).
const MAX_TIME: i64 = 8_640_000_000_000_000;

const MILLION: f64 = 1_000_000.0;

/// Hata, sorunlu alanın adıdır; çağıran ona dersi ekler.
type Checked<T> = Result<T, &'static str>;

pub(crate) fn merge(
    mine: ProgressLedger,
    theirs: ProgressLedger,
) -> Result<ProgressLedger, ProgressError> {
    // Önce bütün biçimler: bozuk bir kayıt "uygulamayı güncelle"yi gizlemesin.
    for r in mine.records.iter().chain(&theirs.records) {
        known_format(r)?;
    }
    let merged = ledger(mine)?
        .merge(&ledger(theirs)?)
        .map_err(|_| error(ProgressErrorKind::AccountMismatch, "", "account_id"))?;
    Ok(ProgressLedger {
        account_id: merged.account_id().to_owned(),
        records: merged
            .entries()
            .map(|e| record(e).map_err(|field| invalid(&e.lesson_id, field)))
            .collect::<Result<_, _>>()?,
    })
}

/// Silme (`deleted`) ya da yeniden başlama kaydı; durum zaten öyleyse `None`.
pub(crate) fn next_generation(
    current: ProgressRecord,
    deleted: bool,
    at: i64,
    device_id: String,
) -> Result<Option<ProgressRecord>, ProgressError> {
    let current = entry(current)?;
    if current.deleted == deleted {
        return Ok(None);
    }
    let lesson_id = current.lesson_id.clone();
    let next = || {
        record(&Entry {
            generation: current.generation.saturating_add(1),
            updated_at: time(at, "updated_at")?,
            device_id: device(device_id, "device_id")?,
            deleted,
            payload: Payload::default(),
            course_id: current.course_id,
            lesson_id: current.lesson_id,
        })
    };
    next().map(Some).map_err(|field| invalid(&lesson_id, field))
}

fn error(kind: ProgressErrorKind, lesson_id: &str, field: &str) -> ProgressError {
    ProgressError {
        kind,
        lesson_id: lesson_id.to_owned(),
        field: field.to_owned(),
    }
}

fn invalid(lesson_id: &str, field: &str) -> ProgressError {
    error(ProgressErrorKind::InvalidRecord, lesson_id, field)
}

fn ledger(from: ProgressLedger) -> Result<Ledger, ProgressError> {
    if from.account_id.is_empty() {
        return Err(invalid("", "account_id"));
    }
    let mut out = Ledger::new(&from.account_id);
    for r in from.records {
        let e = entry(r)?;
        if out.get(&e.course_id, &e.lesson_id).is_some() {
            return Err(invalid(&e.lesson_id, "lesson_id"));
        }
        out.upsert(e);
    }
    Ok(out)
}

fn known_format(r: &ProgressRecord) -> Result<(), ProgressError> {
    if r.format > FORMAT {
        return Err(error(
            ProgressErrorKind::NewerFormat,
            &r.lesson_id,
            "format",
        ));
    }
    Ok(())
}

fn entry(r: ProgressRecord) -> Result<Entry, ProgressError> {
    // Biçim önce: yeni biçimin öteki alanları burada tanınmayabilir.
    known_format(&r)?;
    let lesson_id = r.lesson_id.clone();
    checked_entry(r).map_err(|field| invalid(&lesson_id, field))
}

fn checked_entry(r: ProgressRecord) -> Checked<Entry> {
    if r.format != FORMAT {
        return Err("format");
    }
    // İlk tireye kadar: `gtr-s1` de kabul edilse aynı ders iki kayıt olurdu.
    match r.lesson_id.split_once('-') {
        Some((course, rest)) if course == r.course_id && !course.is_empty() && !rest.is_empty() => {
        }
        _ => return Err("course_id"),
    }
    let payload = Payload {
        runs_base: int(r.runs_base, "runs_base")?,
        runs_by_device: unique(
            r.runs_by_device.into_iter().map(device_runs),
            "runs_by_device",
        )?,
        best_accuracy_millionths: share(r.best_accuracy, "best_accuracy")?,
        best_heard_millionths: share(r.best_heard, "best_heard")?,
        best_bpm: opt(r.best_bpm, "best_bpm")?,
        bests: unique(r.bests.iter().map(attempt), "bests")?,
        last_run_at: r.last_run_at.map(|t| time(t, "last_run_at")).transpose()?,
        passed: pass(r.passed.as_ref(), "passed")?,
        completed: pass(r.completed.as_ref(), "completed")?,
        check: r.check.as_ref().map(check).transpose()?,
        parts: unique(r.parts.iter().map(part), "parts")?,
    };
    if r.deleted && payload != Payload::default() {
        return Err("deleted");
    }
    Ok(Entry {
        generation: int(r.generation, "generation")?,
        updated_at: time(r.updated_at, "updated_at")?,
        device_id: device(r.device_id, "device_id")?,
        course_id: r.course_id,
        lesson_id: r.lesson_id,
        deleted: r.deleted,
        payload,
    })
}

fn record(e: &Entry) -> Checked<ProgressRecord> {
    let p = &e.payload;
    let pass = |p: Pass| ProgressPass {
        at: p.at,
        bpm: p.bpm.map(i64::from),
        criteria: p.criteria.map(i64::from),
    };
    let share = |n: u32| f64::from(n) / MILLION;
    Ok(ProgressRecord {
        format: FORMAT,
        course_id: e.course_id.clone(),
        lesson_id: e.lesson_id.clone(),
        generation: i64::try_from(e.generation).map_err(|_| "generation")?,
        deleted: e.deleted,
        updated_at: e.updated_at,
        device_id: e.device_id.clone(),
        runs_base: p.runs_base.into(),
        runs_by_device: (p.runs_by_device.iter())
            .map(|(id, &runs)| ProgressDeviceRuns {
                device_id: id.clone(),
                runs: runs.into(),
            })
            .collect(),
        best_accuracy: p.best_accuracy_millionths.map(share),
        best_heard: p.best_heard_millionths.map(share),
        best_bpm: p.best_bpm.map(i64::from),
        bests: (p.bests.iter())
            .map(|(&criteria, a)| ProgressAttempt {
                criteria: criteria.into(),
                passed: a.passed,
                bpm: a.bpm.into(),
                correct: a.correct.into(),
                different: a.different.into(),
                unheard: a.unheard.into(),
                at: a.at,
            })
            .collect(),
        last_run_at: p.last_run_at,
        passed: p.passed.map(pass),
        completed: p.completed.map(pass),
        check: p.check.map(check_record).transpose()?,
        parts: (p.parts.iter())
            .map(|(&index, part)| ProgressTestSection {
                index: index.into(),
                passed: part.passed,
                at: part.at,
                criteria: part.criteria.map(i64::from),
            })
            .collect(),
    })
}

fn device_runs(d: ProgressDeviceRuns) -> Checked<(String, u32)> {
    let field = "runs_by_device";
    Ok((device(d.device_id, field)?, int(d.runs, field)?))
}

fn attempt(a: &ProgressAttempt) -> Checked<(u32, Attempt)> {
    let field = "bests";
    if a.correct == 0 && a.different == 0 && a.unheard == 0 {
        return Err(field);
    }
    let attempt = Attempt {
        passed: a.passed,
        bpm: int(a.bpm, field)?,
        correct: int(a.correct, field)?,
        different: int(a.different, field)?,
        unheard: int(a.unheard, field)?,
        at: time(a.at, field)?,
    };
    Ok((version(a.criteria, field)?, attempt))
}

fn pass(p: Option<&ProgressPass>, field: &'static str) -> Checked<Option<Pass>> {
    p.map(|p| {
        Ok(Pass {
            at: time(p.at, field)?,
            bpm: opt(p.bpm, field)?,
            criteria: opt_version(p.criteria, field)?,
        })
    })
    .transpose()
}

fn check(c: &ProgressCheck) -> Checked<Check> {
    let field = "check";
    let code = EVIDENCE.iter().position(|name| *name == c.evidence);
    Ok(Check {
        evidence: code.and_then(|n| u8::try_from(n).ok()).ok_or(field)?,
        at: time(c.at, field)?,
        criteria: opt_version(c.criteria, field)?,
    })
}

fn check_record(c: Check) -> Checked<ProgressCheck> {
    let name = EVIDENCE.get(usize::from(c.evidence)).ok_or("check")?;
    Ok(ProgressCheck {
        evidence: (*name).to_owned(),
        at: c.at,
        criteria: c.criteria.map(i64::from),
    })
}

fn part(p: &ProgressTestSection) -> Checked<(u32, Part)> {
    let field = "parts";
    let part = Part {
        passed: p.passed,
        at: time(p.at, field)?,
        criteria: opt_version(p.criteria, field)?,
    };
    Ok((int(p.index, field)?, part))
}

/// Aynı anahtar iki kez gelirse hangisinin doğru olduğu bilinemez: hata.
fn unique<K: Ord, V>(
    items: impl Iterator<Item = Checked<(K, V)>>,
    field: &'static str,
) -> Checked<BTreeMap<K, V>> {
    let mut out = BTreeMap::new();
    for item in items {
        let (key, value) = item?;
        if out.insert(key, value).is_some() {
            return Err(field);
        }
    }
    Ok(out)
}

fn int<T: TryFrom<i64>>(n: i64, field: &'static str) -> Checked<T> {
    T::try_from(n).map_err(|_| field)
}

fn opt<T: TryFrom<i64>>(n: Option<i64>, field: &'static str) -> Checked<Option<T>> {
    n.map(|n| int(n, field)).transpose()
}

/// Ölçüt sürümü 1'den başlar.
fn version(n: i64, field: &'static str) -> Checked<u32> {
    int(n, field).and_then(|v| if v == 0 { Err(field) } else { Ok(v) })
}

fn opt_version(n: Option<i64>, field: &'static str) -> Checked<Option<u32>> {
    n.map(|n| version(n, field)).transpose()
}

fn time(at: i64, field: &'static str) -> Checked<i64> {
    if (-MAX_TIME..=MAX_TIME).contains(&at) {
        Ok(at)
    } else {
        Err(field)
    }
}

/// 0 ile 1 arası oran → milyonda bir, yuvarlanmış. NaN aralıkta değildir.
fn share(x: Option<f64>, field: &'static str) -> Checked<Option<u32>> {
    match x {
        None => Ok(None),
        Some(x) if (0.0..=1.0).contains(&x) => Ok(Some((x * MILLION).round() as u32)),
        Some(_) => Err(field),
    }
}

/// Küçük harfli UUID: aynı kimliğin iki yazılışı iki cihaz sayılırdı.
fn device(id: String, field: &'static str) -> Checked<String> {
    let ok = id.len() == 36
        && id.bytes().enumerate().all(|(i, b)| match i {
            8 | 13 | 18 | 23 => b == b'-',
            _ => matches!(b, b'0'..=b'9' | b'a'..=b'f'),
        });
    if ok {
        Ok(id)
    } else {
        Err(field)
    }
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;
    use crate::api::{delete_progress, merge_progress, restart_progress};

    const PHONE: &str = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    const TABLET: &str = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
    const NOW: i64 = 1_798_000_000_000;

    fn full() -> ProgressRecord {
        ProgressRecord {
            format: 2,
            course_id: "gtr".into(),
            lesson_id: "gtr-s1-m02-02".into(),
            generation: 3,
            deleted: false,
            updated_at: NOW,
            device_id: PHONE.into(),
            runs_base: 4,
            runs_by_device: vec![ProgressDeviceRuns {
                device_id: PHONE.into(),
                runs: 2,
            }],
            best_accuracy: Some(0.844_9),
            best_heard: Some(1.0),
            best_bpm: Some(90),
            bests: vec![ProgressAttempt {
                criteria: 1,
                passed: true,
                bpm: 90,
                correct: 29,
                different: 2,
                unheard: 1,
                at: NOW,
            }],
            last_run_at: Some(NOW),
            passed: Some(ProgressPass {
                at: NOW,
                bpm: Some(60),
                criteria: None,
            }),
            completed: Some(ProgressPass {
                at: NOW,
                bpm: None,
                criteria: Some(1),
            }),
            check: Some(ProgressCheck {
                evidence: "drill_pass".into(),
                at: NOW,
                criteria: Some(1),
            }),
            parts: vec![ProgressTestSection {
                index: 2,
                passed: true,
                at: NOW,
                criteria: Some(1),
            }],
        }
    }

    fn book(records: Vec<ProgressRecord>) -> ProgressLedger {
        ProgressLedger {
            account_id: "a".into(),
            records,
        }
    }

    fn with(change: impl FnOnce(&mut ProgressRecord)) -> ProgressRecord {
        let mut r = full();
        change(&mut r);
        r
    }

    fn merged(a: ProgressRecord, b: ProgressRecord) -> ProgressRecord {
        let out = merge_progress(book(vec![a]), book(vec![b])).unwrap();
        assert_eq!(out.records.len(), 1);
        out.records[0].clone()
    }

    #[test]
    fn every_field_survives_the_bridge() {
        let out = merge_progress(book(vec![full()]), book(vec![])).unwrap();
        assert_eq!(out, book(vec![full()]));
        assert_eq!(merged(full(), full()), full());
    }

    #[test]
    fn a_share_is_rounded_once_and_then_stays() {
        for x in [0.000_249, 2.0 / 3.0, 29.0 / 31.0] {
            let r = with(|r| r.best_accuracy = Some(x));
            let once = merged(r.clone(), r);
            assert!((once.best_accuracy.unwrap() - x).abs() <= 0.000_000_5);
            assert_eq!(merged(once.clone(), once.clone()), once);
        }
    }

    #[test]
    fn a_newer_record_is_reported_before_a_damaged_one() {
        let damaged = with(|r| r.best_bpm = Some(-1));
        let newer = with(|r| r.format = 3);
        for (a, b) in [(&damaged, &newer), (&newer, &damaged)] {
            let e = merge_progress(book(vec![a.clone()]), book(vec![b.clone()])).unwrap_err();
            assert_eq!(e.kind, ProgressErrorKind::NewerFormat);
        }
    }

    #[test]
    fn the_course_is_the_text_before_the_first_hyphen() {
        for (course, lesson) in [("gtr-s1", "gtr-s1-m02-02"), ("", "-s1"), ("gtr", "gtr-")] {
            let r = with(|r| {
                r.course_id = course.into();
                r.lesson_id = lesson.into();
            });
            let e = merge_progress(book(vec![r]), book(vec![])).unwrap_err();
            assert_eq!(e.field, "course_id");
        }
    }

    #[test]
    fn evidence_travels_by_name() {
        for name in ["self_report", "tuner_check", "drill_pass", "test_pass"] {
            let r = with(|r| r.check.as_mut().unwrap().evidence = name.into());
            assert_eq!(merged(r.clone(), r.clone()), r);
        }
        // Güç sırası addan gelir: ölçülen, alıştırmayı ve öz bildirimi yener.
        let check = |name: &str| with(|r| r.check.as_mut().unwrap().evidence = name.into());
        let winner = |a, b| merged(check(a), check(b)).check.unwrap().evidence;
        assert_eq!(winner("self_report", "drill_pass"), "drill_pass");
        assert_eq!(winner("tuner_check", "drill_pass"), "tuner_check");
        assert_eq!(winner("test_pass", "drill_pass"), "test_pass");
    }

    #[test]
    fn a_newer_format_is_refused_before_anything_else() {
        let newer = with(|r| {
            r.format = 3;
            r.check.as_mut().unwrap().evidence = "camera_pass".into();
        });
        let want = Err(ProgressError {
            kind: ProgressErrorKind::NewerFormat,
            lesson_id: "gtr-s1-m02-02".into(),
            field: "format".into(),
        });
        for (a, b) in [(newer.clone(), full()), (full(), newer.clone())] {
            assert_eq!(merge_progress(book(vec![a]), book(vec![b])), want);
        }
        assert_eq!(
            delete_progress(newer, NOW, PHONE.into()).unwrap_err().kind,
            ProgressErrorKind::NewerFormat
        );
    }

    #[test]
    fn two_accounts_never_mix() {
        let other = ProgressLedger {
            account_id: "b".into(),
            records: vec![full()],
        };
        let e = merge_progress(book(vec![full()]), other).unwrap_err();
        assert_eq!(e.kind, ProgressErrorKind::AccountMismatch);
        let nobody = ProgressLedger {
            account_id: String::new(),
            records: vec![],
        };
        let e = merge_progress(nobody.clone(), nobody).unwrap_err();
        assert_eq!((e.kind, e.field.as_str()), (INVALID, "account_id"));
    }

    const INVALID: ProgressErrorKind = ProgressErrorKind::InvalidRecord;

    #[test]
    fn a_wrong_value_names_its_field_and_nothing_is_cut() {
        type Case = (&'static str, fn(&mut ProgressRecord));
        let cases: Vec<Case> = vec![
            ("format", |r| r.format = 1),
            ("format", |r| r.format = -1),
            ("course_id", |r| r.course_id = String::new()),
            ("course_id", |r| r.course_id = "ear".into()),
            ("course_id", |r| r.course_id = "ostinato".into()),
            ("course_id", |r| r.lesson_id = "gtr-".into()),
            ("course_id", |r| r.lesson_id = "gtr2-s1".into()),
            ("generation", |r| r.generation = -1),
            ("updated_at", |r| r.updated_at = i64::MAX),
            ("updated_at", |r| r.updated_at = i64::MIN),
            ("device_id", |r| r.device_id = String::new()),
            ("device_id", |r| r.device_id = PHONE.to_uppercase()),
            ("device_id", |r| r.device_id = PHONE.replace('-', "a")),
            ("device_id", |r| r.device_id = "é".repeat(18)),
            ("runs_base", |r| r.runs_base = -1),
            // Kırpılsaydı 0 olurdu.
            ("runs_base", |r| r.runs_base = 1 << 32),
            ("runs_by_device", |r| r.runs_by_device[0].runs = 1 << 32),
            ("runs_by_device", |r| {
                r.runs_by_device[0].device_id = "in-memory".into();
            }),
            ("runs_by_device", |r| {
                let same = r.runs_by_device[0].clone();
                r.runs_by_device.push(same);
            }),
            ("best_accuracy", |r| r.best_accuracy = Some(f64::NAN)),
            ("best_accuracy", |r| r.best_accuracy = Some(1.000_1)),
            ("best_heard", |r| r.best_heard = Some(-0.1)),
            ("best_heard", |r| r.best_heard = Some(f64::INFINITY)),
            ("best_bpm", |r| r.best_bpm = Some(65_536)),
            ("bests", |r| r.bests[0].criteria = 0),
            ("bests", |r| r.bests[0].bpm = 65_536),
            ("bests", |r| r.bests[0].correct = -1),
            ("bests", |r| r.bests[0].different = 1 << 32),
            ("bests", |r| r.bests[0].unheard = 1 << 32),
            ("bests", |r| r.bests[0].at = i64::MAX),
            ("bests", |r| {
                let b = &mut r.bests[0];
                (b.correct, b.different, b.unheard) = (0, 0, 0);
            }),
            ("bests", |r| {
                let same = r.bests[0].clone();
                r.bests.push(same);
            }),
            ("last_run_at", |r| r.last_run_at = Some(i64::MAX)),
            ("passed", |r| r.passed.as_mut().unwrap().at = i64::MIN),
            ("passed", |r| {
                r.passed.as_mut().unwrap().bpm = Some(65_536);
            }),
            ("completed", |r| {
                r.completed.as_mut().unwrap().criteria = Some(0);
            }),
            ("check", |r| {
                r.check.as_mut().unwrap().evidence = "camera_pass".into();
            }),
            ("check", |r| {
                r.check.as_mut().unwrap().evidence = "Self_Report".into();
            }),
            ("check", |r| {
                r.check.as_mut().unwrap().evidence = String::new();
            }),
            ("check", |r| r.check.as_mut().unwrap().at = i64::MAX),
            ("check", |r| {
                r.check.as_mut().unwrap().criteria = Some(-1);
            }),
            ("parts", |r| r.parts[0].index = -1),
            ("parts", |r| r.parts[0].at = i64::MAX),
            ("parts", |r| r.parts[0].criteria = Some(1 << 32)),
            ("parts", |r| {
                let same = r.parts[0].clone();
                r.parts.push(same);
            }),
            ("deleted", |r| r.deleted = true),
        ];
        for (i, (field, change)) in cases.into_iter().enumerate() {
            let bad = with(change);
            let lesson = bad.lesson_id.clone();
            for (a, b) in [
                (vec![bad.clone()], vec![full()]),
                (vec![full()], vec![bad.clone()]),
            ] {
                let e = merge_progress(book(a), book(b)).unwrap_err();
                assert_eq!(
                    (e.kind, e.lesson_id, e.field.as_str()),
                    (INVALID, lesson.clone(), field),
                    "vaka {i}"
                );
            }
        }
    }

    #[test]
    fn the_same_lesson_twice_in_one_ledger_is_an_error() {
        let e = merge_progress(book(vec![full(), full()]), book(vec![])).unwrap_err();
        assert_eq!((e.kind, e.field.as_str()), (INVALID, "lesson_id"));
    }

    #[test]
    fn the_largest_values_pass() {
        let r = with(|r| {
            r.generation = i64::MAX;
            r.runs_base = u32::MAX.into();
            r.best_bpm = Some(u16::MAX.into());
            r.updated_at = MAX_TIME;
            r.last_run_at = Some(-MAX_TIME);
        });
        assert_eq!(merged(r.clone(), r.clone()), r);
        // Bir sonraki nesil sığmaz: hata, taşma değil.
        let e = delete_progress(r, NOW, PHONE.into()).unwrap_err();
        assert_eq!((e.kind, e.field.as_str()), (INVALID, "generation"));
    }

    #[test]
    fn delete_and_restart_raise_the_generation_by_one() {
        let gone = delete_progress(full(), NOW + 1, TABLET.into())
            .unwrap()
            .unwrap();
        assert_eq!((gone.generation, gone.deleted), (4, true));
        assert_eq!(
            (gone.updated_at, gone.device_id.as_str()),
            (NOW + 1, TABLET)
        );
        assert_eq!((gone.runs_base, gone.passed.is_none()), (0, true));
        // Aynı şey iki kez istenirse hiçbir şey yazılmaz.
        assert_eq!(delete_progress(gone.clone(), NOW, PHONE.into()), Ok(None));
        assert_eq!(restart_progress(full(), NOW, PHONE.into()), Ok(None));

        let again = restart_progress(gone.clone(), NOW + 2, PHONE.into())
            .unwrap()
            .unwrap();
        assert_eq!((again.generation, again.deleted), (5, false));
        assert_eq!(merged(gone.clone(), full()), gone);
        assert_eq!(merged(gone, again.clone()), again);
    }

    #[test]
    fn a_wrong_time_or_device_does_not_delete() {
        let e = delete_progress(full(), i64::MAX, PHONE.into()).unwrap_err();
        assert_eq!(e.field, "updated_at");
        let e = delete_progress(full(), NOW, "phone".into()).unwrap_err();
        assert_eq!(e.field, "device_id");
    }

    #[test]
    fn an_unknown_code_from_the_merge_is_an_error_not_a_name() {
        let check = Check {
            evidence: 4,
            at: NOW,
            criteria: None,
        };
        assert_eq!(check_record(check), Err("check"));
    }
}

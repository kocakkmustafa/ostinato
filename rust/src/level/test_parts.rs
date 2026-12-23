//! Bölüm bölüm geçilen sınav (Dart `mergeSectionResult`, `testPassOf`, sınav ekranının sıradaki
//! bölümü). Bölümün kimliği ders dosyasındaki sırasıdır; geçilen bölüm geçilmiş kalır.

use std::collections::BTreeMap;

/// Bir bölümün son sonucu (Dart `TestSectionResult`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PartResult {
    pub passed: bool,
    /// Epoch'tan beri milisaniye.
    pub at_ms: i64,
    pub criteria: Option<i64>,
}

/// Bölüm sırası → sonuç.
pub type Parts = BTreeMap<usize, PartResult>;

/// Bölümlerden çıkan sınav geçişi.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TestPass {
    pub at_ms: i64,
    pub criteria: Option<i64>,
}

/// Geçiş kalır; onun dışında son sonuç yazılır.
#[must_use]
pub fn merge_part(old: Option<PartResult>, next: PartResult) -> PartResult {
    old.filter(|o| o.passed).unwrap_or(next)
}

/// Gerekli bölümlerden henüz geçilmemiş ilki.
#[must_use]
pub fn next_part(parts: &Parts, required: &[usize]) -> Option<usize> {
    let passed = |i: &usize| parts.get(i).is_some_and(|p| p.passed);
    required.iter().find(|i| !passed(i)).copied()
}

/// Bütün gerekli bölümler geçildiyse sınav geçişi: gereken son geçişin zamanı ve en düşük ölçüt
/// sürümü (birinde yoksa yok).
#[must_use]
pub fn test_pass(parts: &Parts, required: &[usize]) -> Option<TestPass> {
    if next_part(parts, required).is_some() {
        return None;
    }
    let needed = || required.iter().filter_map(|i| parts.get(i));
    let versions: Option<Vec<i64>> = needed().map(|p| p.criteria).collect();
    Some(TestPass {
        at_ms: needed().map(|p| p.at_ms).max()?,
        criteria: versions.and_then(|v| v.into_iter().min()),
    })
}

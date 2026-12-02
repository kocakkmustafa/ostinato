//! Dart altın vektör kümesi okuyucusu (OST-063 R1).
//!
//! Küme `tool/rust_parity_export.dart` ile üretilir (`rust/parity/golden/`):
//! `manifest.json` + f64 little-endian ikililer. Her dosya okunurken manifestteki
//! SHA-256 ve örnek sayısıyla DOĞRULANIR; bozuk ya da bayat bir dosya sessizce
//! okunmaz.

use std::collections::HashMap;
use std::fmt::Write as _;
use std::path::{Component, Path, PathBuf};

use serde::Deserialize;
use sha2::{Digest, Sha256};

/// Manifest şeması.
pub const SCHEMA: &str = "ostinato-parity-golden-1";

/// Altın küme hataları.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum GoldenError {
    /// Dosya okunamadı.
    Io(String),
    /// Manifest bozuk.
    Json(String),
    /// Manifestte bu kimlikte dosya yok.
    Missing(String),
    /// Dosyanın SHA-256'sı manifestle uyuşmuyor.
    Sha256Mismatch {
        /// Dosya kimliği.
        id: String,
        /// Manifestteki özet.
        expected: String,
        /// Hesaplanan özet.
        actual: String,
    },
    /// Bayt uzunluğu `örnek × 8` değil.
    BadLength {
        /// Dosya kimliği.
        id: String,
    },
}

#[derive(Debug, Clone, Deserialize)]
struct FileEntry {
    id: String,
    path: String,
    samples: usize,
    sha256: String,
}

/// Manifestteki bir karşılaştırma vakası.
#[derive(Debug, Clone, Deserialize)]
pub struct Case {
    /// Vaka kimliği.
    pub id: String,
    /// `libm` · `dft` · `dft-error`.
    pub kind: String,
    /// `libm` için işlev adı (`sin`, `cos`, `exp`, `ln`, `pow2`, `pow10`, `sqrt`).
    #[serde(default)]
    pub func: Option<String>,
    /// Girdi dosyası kimliği.
    #[serde(default)]
    pub input: Option<String>,
    /// Beklenen (Dart) çıktı dosyası kimliği.
    #[serde(default)]
    pub expected: Option<String>,
    /// `tolerances.v1.json` satır kimliği.
    pub tolerance: String,
}

impl Case {
    /// Vakanın dosya kimlikleri (girdi, beklenen).
    #[must_use]
    pub fn files(&self) -> Vec<String> {
        [&self.input, &self.expected]
            .into_iter()
            .flatten()
            .cloned()
            .collect()
    }
}

#[derive(Deserialize)]
struct ManifestRaw {
    schema: String,
    files: Vec<FileEntry>,
    cases: Vec<Case>,
}

/// Açılmış altın küme.
#[derive(Debug)]
pub struct Golden {
    dir: PathBuf,
    files: HashMap<String, FileEntry>,
    cases: Vec<Case>,
}

/// Bayt dizisinin küçük harfli onaltılık SHA-256'sı.
#[must_use]
pub fn sha256_hex(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    let mut out = String::with_capacity(64);
    for b in digest {
        let _ = write!(out, "{b:02x}");
    }
    out
}

impl Golden {
    /// `dir/manifest.json` dosyasını açar.
    ///
    /// # Errors
    /// Manifest okunamaz, bozuk ya da şeması yanlışsa.
    pub fn open(dir: &Path) -> Result<Golden, GoldenError> {
        let text = std::fs::read_to_string(dir.join("manifest.json"))
            .map_err(|e| GoldenError::Io(format!("manifest.json: {e}")))?;
        let raw: ManifestRaw =
            serde_json::from_str(&text).map_err(|e| GoldenError::Json(e.to_string()))?;
        if raw.schema != SCHEMA {
            return Err(GoldenError::Json(format!(
                "şema {:?}, beklenen {SCHEMA:?}",
                raw.schema
            )));
        }
        let files = raw.files.into_iter().map(|f| (f.id.clone(), f)).collect();
        Ok(Golden {
            dir: dir.to_owned(),
            files,
            cases: raw.cases,
        })
    }

    /// Manifestteki vakalar.
    #[must_use]
    pub fn cases(&self) -> &[Case] {
        &self.cases
    }

    /// Yoluna (`libm/sin.in.f64`) göre dosya kimliği.
    #[must_use]
    pub fn file_id_for_path(&self, path: &str) -> Option<String> {
        self.files
            .values()
            .find(|f| f.path == path)
            .map(|f| f.id.clone())
    }

    /// Dosyayı okur, SHA-256 ve uzunluğu doğrular, `f64` (LE) dizisine çevirir.
    ///
    /// # Errors
    /// Kimlik manifestte yoksa, dosya okunamazsa, özet ya da uzunluk uyuşmazsa.
    pub fn read(&self, id: &str) -> Result<Vec<f64>, GoldenError> {
        let entry = self
            .files
            .get(id)
            .ok_or_else(|| GoldenError::Missing(id.to_owned()))?;
        // Yol yalnız altın klasörün ALTINDA olabilir (mutlak yol / `..` reddedilir).
        if !Path::new(&entry.path)
            .components()
            .all(|c| matches!(c, Component::Normal(_)))
        {
            return Err(GoldenError::Io(format!("güvensiz yol: {}", entry.path)));
        }
        let bytes = std::fs::read(self.dir.join(&entry.path))
            .map_err(|e| GoldenError::Io(format!("{}: {e}", entry.path)))?;
        let actual = sha256_hex(&bytes);
        if actual != entry.sha256 {
            return Err(GoldenError::Sha256Mismatch {
                id: id.to_owned(),
                expected: entry.sha256.clone(),
                actual,
            });
        }
        if bytes.len() != entry.samples.saturating_mul(8) {
            return Err(GoldenError::BadLength { id: id.to_owned() });
        }
        // Uzunluk yukarıda `örnek × 8` olarak doğrulandı: artık parça kalmaz.
        let (chunks, _) = bytes.as_chunks::<8>();
        Ok(chunks.iter().map(|c| f64::from_le_bytes(*c)).collect())
    }
}

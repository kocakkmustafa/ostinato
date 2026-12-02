//! Altın küme okuyucusunun HATA yolları (OST-063 K2/K3): bozuk, eksik, bayat ya da
//! yanlış uzunluklu girdi sessizce okunmaz.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

use std::path::{Path, PathBuf};

use ostinato_parity::golden::{sha256_hex, Golden, GoldenError, SCHEMA};

fn scratch(name: &str) -> PathBuf {
    let dir = Path::new(env!("CARGO_TARGET_TMPDIR")).join(format!("golden-err-{name}"));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

fn manifest(schema: &str, sha: &str, samples: usize) -> String {
    format!(
        r#"{{"schema":"{schema}","files":[{{"id":"a","path":"a.f64","samples":{samples},"sha256":"{sha}"}}],
"cases":[{{"id":"c","kind":"dft","input":"a","expected":"a","tolerance":"fft.rel_l2"}},
{{"id":"d","kind":"dft-error","input":"a","tolerance":"fft.rel_l2"}}]}}"#
    )
}

#[test]
fn sha256_hex_matches_known_vectors() {
    assert_eq!(
        sha256_hex(b""),
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    );
    assert_eq!(
        sha256_hex(b"abc"),
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    );
}

#[test]
fn missing_manifest_is_io_error() {
    let dir = scratch("nomanifest");
    assert!(matches!(Golden::open(&dir), Err(GoldenError::Io(_))));
}

#[test]
fn broken_manifest_is_json_error() {
    let dir = scratch("brokenjson");
    std::fs::write(dir.join("manifest.json"), "{ bozuk").unwrap();
    assert!(matches!(Golden::open(&dir), Err(GoldenError::Json(_))));
}

#[test]
fn wrong_schema_is_rejected() {
    let dir = scratch("schema");
    std::fs::write(dir.join("manifest.json"), manifest("baska-sema", "00", 1)).unwrap();
    assert!(matches!(Golden::open(&dir), Err(GoldenError::Json(_))));
}

#[test]
fn good_file_reads_and_lookup_helpers_work() {
    let dir = scratch("good");
    let bytes: Vec<u8> = [1.5_f64, -2.25]
        .iter()
        .flat_map(|v| v.to_le_bytes())
        .collect();
    std::fs::write(dir.join("a.f64"), &bytes).unwrap();
    std::fs::write(
        dir.join("manifest.json"),
        manifest(SCHEMA, &sha256_hex(&bytes), 2),
    )
    .unwrap();
    let g = Golden::open(&dir).unwrap();
    assert_eq!(g.read("a").unwrap(), vec![1.5, -2.25]);
    assert_eq!(g.file_id_for_path("a.f64").as_deref(), Some("a"));
    assert_eq!(g.file_id_for_path("yok.f64"), None);
    assert_eq!(g.cases().len(), 2);
    assert_eq!(g.cases()[0].files(), vec!["a".to_owned(), "a".to_owned()]);
    assert_eq!(g.cases()[1].files(), vec!["a".to_owned()]);
}

#[test]
fn unknown_id_is_missing() {
    let dir = scratch("unknownid");
    std::fs::write(dir.join("a.f64"), []).unwrap();
    std::fs::write(
        dir.join("manifest.json"),
        manifest(SCHEMA, &sha256_hex(&[]), 0),
    )
    .unwrap();
    let g = Golden::open(&dir).unwrap();
    assert_eq!(g.read("yok"), Err(GoldenError::Missing("yok".to_owned())));
}

#[test]
fn listed_but_absent_file_is_io_error() {
    let dir = scratch("absentfile");
    std::fs::write(dir.join("manifest.json"), manifest(SCHEMA, "00", 1)).unwrap();
    let g = Golden::open(&dir).unwrap();
    assert!(matches!(g.read("a"), Err(GoldenError::Io(_))));
}

#[test]
fn paths_outside_the_golden_dir_are_rejected() {
    for bad in ["../a.f64", "/etc/hosts", "x/../../a.f64"] {
        let dir = scratch("traversal");
        let text = manifest(SCHEMA, "00", 1).replace("a.f64", bad);
        std::fs::write(dir.join("manifest.json"), text).unwrap();
        let g = Golden::open(&dir).unwrap();
        match g.read("a") {
            Err(GoldenError::Io(m)) => assert!(m.contains("güvensiz yol"), "{bad}: {m}"),
            other => panic!("{bad}: beklenen güvensiz yol hatası, gelen {other:?}"),
        }
    }
}

#[test]
fn wrong_sha_is_rejected() {
    let dir = scratch("sha");
    std::fs::write(dir.join("a.f64"), 1.0_f64.to_le_bytes()).unwrap();
    std::fs::write(dir.join("manifest.json"), manifest(SCHEMA, "00", 1)).unwrap();
    let g = Golden::open(&dir).unwrap();
    assert!(matches!(
        g.read("a"),
        Err(GoldenError::Sha256Mismatch { .. })
    ));
}

#[test]
fn wrong_length_is_rejected_even_when_sha_matches() {
    let dir = scratch("length");
    let bytes = 1.0_f64.to_le_bytes();
    std::fs::write(dir.join("a.f64"), bytes).unwrap();
    // Manifest 2 örnek diyor, dosya 1 örnek.
    std::fs::write(
        dir.join("manifest.json"),
        manifest(SCHEMA, &sha256_hex(&bytes), 2),
    )
    .unwrap();
    let g = Golden::open(&dir).unwrap();
    assert_eq!(
        g.read("a"),
        Err(GoldenError::BadLength { id: "a".to_owned() })
    );
}

//! Ders dosyaları için katı JSON okuyucusu: `motion_content` paketinin `StrictJsonDecoder`'ı ile
//! aynı kabul kümesi ve aynı hata kodu (çekirdek `6f3ccde2`, `strict_json.dart`).
//!
//! Yalnız tam sayı vardır; yinelenen anahtar, aşırı büyüklük ve bozuk UTF-8 reddedilir. Ek
//! bağımlılık yoktur. Uzunluk sınırları Dart gibi UTF-16 birimiyle sayılır.

/// Girdi sınırları (Dart `StrictJsonLimits` varsayılanları).
pub const MAX_BYTES: usize = 1024 * 1024;
pub const MAX_NESTING: usize = 16;
pub const MAX_STRING_LENGTH: usize = 16 * 1024;
pub const MAX_COLLECTION_ENTRIES: usize = 8192;
pub const MAX_OBJECT_ENTRIES: usize = 128;

/// Dart `ContentErrorCode`'un ders okumada görülen dört değeri.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ContentErrorCode {
    Parse,
    DuplicateJsonKey,
    ResourceLimit,
    Schema,
}

impl ContentErrorCode {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Parse => "parse",
            Self::DuplicateJsonKey => "duplicateJsonKey",
            Self::ResourceLimit => "resourceLimit",
            Self::Schema => "schema",
        }
    }
}

/// Çözülmüş değer; nesne anahtarları dosyadaki sırayla.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Json {
    Null,
    Bool(bool),
    Int(i64),
    Str(String),
    List(Vec<Json>),
    Object(Vec<(String, Json)>),
}

impl Json {
    /// Nesnenin alanı; nesne değilse ya da alan yoksa `None`.
    #[must_use]
    pub fn get(&self, key: &str) -> Option<&Json> {
        match self {
            Self::Object(fields) => fields.iter().find(|(k, _)| k == key).map(|(_, v)| v),
            _ => None,
        }
    }

    #[must_use]
    pub fn as_str(&self) -> Option<&str> {
        match self {
            Self::Str(s) => Some(s),
            _ => None,
        }
    }

    #[must_use]
    pub fn as_int(&self) -> Option<i64> {
        match self {
            Self::Int(i) => Some(*i),
            _ => None,
        }
    }

    #[must_use]
    pub fn as_bool(&self) -> Option<bool> {
        match self {
            Self::Bool(b) => Some(*b),
            _ => None,
        }
    }

    #[must_use]
    pub fn as_list(&self) -> Option<&[Json]> {
        match self {
            Self::List(v) => Some(v),
            _ => None,
        }
    }

    #[must_use]
    pub fn as_object(&self) -> Option<&[(String, Json)]> {
        match self {
            Self::Object(v) => Some(v),
            _ => None,
        }
    }
}

type Parsed<T> = Result<T, ContentErrorCode>;

/// Baytları çözer.
///
/// # Errors
/// Dart'ın aynı girdide verdiği [`ContentErrorCode`].
pub fn decode(bytes: &[u8]) -> Parsed<Json> {
    if bytes.len() > MAX_BYTES {
        return Err(ContentErrorCode::ResourceLimit);
    }
    let text = std::str::from_utf8(bytes).map_err(|_| ContentErrorCode::Parse)?;
    // Dart `utf8.decode` baştaki tek BOM'u atar.
    let text = text.strip_prefix('\u{feff}').unwrap_or(text);
    let mut p = Parser { rest: text };
    let value = p.value(0)?;
    p.skip_whitespace();
    if p.rest.is_empty() {
        Ok(value)
    } else {
        Err(ContentErrorCode::Parse)
    }
}

struct Parser<'a> {
    rest: &'a str,
}

impl Parser<'_> {
    fn skip_whitespace(&mut self) {
        self.rest = self.rest.trim_start_matches([' ', '\t', '\n', '\r']);
    }

    fn consume(&mut self, token: &str) -> bool {
        match self.rest.strip_prefix(token) {
            Some(rest) => {
                self.rest = rest;
                true
            }
            None => false,
        }
    }

    fn expect(&mut self, token: &str) -> Parsed<()> {
        if self.consume(token) {
            Ok(())
        } else {
            Err(ContentErrorCode::Parse)
        }
    }

    fn next_char(&mut self) -> Parsed<char> {
        let mut chars = self.rest.chars();
        let c = chars.next().ok_or(ContentErrorCode::Parse)?;
        self.rest = chars.as_str();
        Ok(c)
    }

    fn value(&mut self, depth: usize) -> Parsed<Json> {
        self.skip_whitespace();
        match self.rest.chars().next() {
            Some('{') => self.object(depth),
            Some('[') => self.list(depth),
            Some('"') => self.string().map(Json::Str),
            Some('t') => self.expect("true").map(|()| Json::Bool(true)),
            Some('f') => self.expect("false").map(|()| Json::Bool(false)),
            Some('n') => self.expect("null").map(|()| Json::Null),
            Some('-' | '0'..='9') => self.integer().map(Json::Int),
            _ => Err(ContentErrorCode::Parse),
        }
    }

    fn object(&mut self, depth: usize) -> Parsed<Json> {
        if depth >= MAX_NESTING {
            return Err(ContentErrorCode::ResourceLimit);
        }
        self.expect("{")?;
        let mut fields: Vec<(String, Json)> = Vec::new();
        self.skip_whitespace();
        if self.consume("}") {
            return Ok(Json::Object(fields));
        }
        loop {
            if fields.len() >= MAX_OBJECT_ENTRIES {
                return Err(ContentErrorCode::ResourceLimit);
            }
            self.skip_whitespace();
            if !self.rest.starts_with('"') {
                return Err(ContentErrorCode::Parse);
            }
            let key = self.string()?;
            if fields.iter().any(|(k, _)| *k == key) {
                return Err(ContentErrorCode::DuplicateJsonKey);
            }
            self.skip_whitespace();
            self.expect(":")?;
            let value = self.value(depth + 1)?;
            fields.push((key, value));
            self.skip_whitespace();
            if self.consume("}") {
                return Ok(Json::Object(fields));
            }
            self.expect(",")?;
        }
    }

    fn list(&mut self, depth: usize) -> Parsed<Json> {
        if depth >= MAX_NESTING {
            return Err(ContentErrorCode::ResourceLimit);
        }
        self.expect("[")?;
        let mut items: Vec<Json> = Vec::new();
        self.skip_whitespace();
        if self.consume("]") {
            return Ok(Json::List(items));
        }
        loop {
            if items.len() >= MAX_COLLECTION_ENTRIES {
                return Err(ContentErrorCode::ResourceLimit);
            }
            items.push(self.value(depth + 1)?);
            self.skip_whitespace();
            if self.consume("]") {
                return Ok(Json::List(items));
            }
            self.expect(",")?;
        }
    }

    fn string(&mut self) -> Parsed<String> {
        self.expect("\"")?;
        let mut out = String::new();
        let mut length = 0_usize;
        loop {
            let c = match self.next_char()? {
                '"' => return Ok(out),
                c if c < ' ' => return Err(ContentErrorCode::Parse),
                '\\' => self.escape()?,
                c => c,
            };
            out.push(c);
            length += c.len_utf16();
            if length > MAX_STRING_LENGTH {
                return Err(ContentErrorCode::ResourceLimit);
            }
        }
    }

    fn escape(&mut self) -> Parsed<char> {
        Ok(match self.next_char()? {
            c @ ('"' | '\\' | '/') => c,
            'b' => '\u{8}',
            'f' => '\u{c}',
            'n' => '\n',
            'r' => '\r',
            't' => '\t',
            'u' => {
                let first = self.hex_unit()?;
                if !(0xd800..=0xdbff).contains(&first) {
                    // Tek başına alt yarım `from_u32`de düşer.
                    return char::from_u32(first).ok_or(ContentErrorCode::Parse);
                }
                self.expect("\\u")?;
                let second = self.hex_unit()?;
                if !(0xdc00..=0xdfff).contains(&second) {
                    return Err(ContentErrorCode::Parse);
                }
                let code = 0x1_0000 + ((first - 0xd800) << 10) + (second - 0xdc00);
                char::from_u32(code).ok_or(ContentErrorCode::Parse)?
            }
            _ => return Err(ContentErrorCode::Parse),
        })
    }

    fn hex_unit(&mut self) -> Parsed<u32> {
        let mut value = 0_u32;
        for _ in 0..4 {
            let digit = self.next_char()?.to_digit(16);
            value = value * 16 + digit.ok_or(ContentErrorCode::Parse)?;
        }
        Ok(value)
    }

    fn integer(&mut self) -> Parsed<i64> {
        let body = self.rest.strip_prefix('-').unwrap_or(self.rest);
        let sign = self.rest.len() - body.len();
        let digits = body.len() - body.trim_start_matches(|c: char| c.is_ascii_digit()).len();
        if digits == 0 || (digits > 1 && body.starts_with('0')) {
            return Err(ContentErrorCode::Parse);
        }
        let (number, rest) = self.rest.split_at(sign + digits);
        if rest.starts_with(['.', 'e', 'E']) {
            return Err(ContentErrorCode::Parse);
        }
        self.rest = rest;
        number.parse().map_err(|_| ContentErrorCode::ResourceLimit)
    }
}

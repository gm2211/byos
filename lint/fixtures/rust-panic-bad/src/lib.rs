//! Must fail the panic rule once for each of the three lints.
pub fn first(input: &[u8]) -> u8 {
    *input.first().unwrap()
}

pub fn text(input: &[u8]) -> &str {
    std::str::from_utf8(input).expect("caller sent UTF-8")
}

pub fn reject(input: &[u8]) {
    if input.is_empty() {
        panic!("empty input");
    }
}

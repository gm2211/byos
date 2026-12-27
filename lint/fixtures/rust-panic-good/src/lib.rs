//! Must pass the panic rule: errors are returned, and test code may unwrap.
pub fn first(input: &[u8]) -> Option<u8> {
    input.first().copied()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_first_byte() {
        assert_eq!(first(b"a").unwrap(), b'a');
    }
}

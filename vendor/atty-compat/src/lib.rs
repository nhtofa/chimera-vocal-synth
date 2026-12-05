//! Compatibility for the terminal-detection interface used by nih_log.
use std::io::{self, IsTerminal};

#[derive(Clone, Copy, Debug)]
pub enum Stream {
    Stdout,
    Stderr,
    Stdin,
}

pub fn is(stream: Stream) -> bool {
    match stream {
        Stream::Stdout => io::stdout().is_terminal(),
        Stream::Stderr => io::stderr().is_terminal(),
        Stream::Stdin => io::stdin().is_terminal(),
    }
}

pub fn isnt(stream: Stream) -> bool {
    !is(stream)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reports_the_standard_library_result_for_each_stream() {
        for (stream, expected) in [
            (Stream::Stdout, io::stdout().is_terminal()),
            (Stream::Stderr, io::stderr().is_terminal()),
            (Stream::Stdin, io::stdin().is_terminal()),
        ] {
            assert_eq!(is(stream), expected);
            assert_eq!(isnt(stream), !expected);
        }
    }
}
